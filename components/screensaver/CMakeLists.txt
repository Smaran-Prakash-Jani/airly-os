# Airly Screen Saver: after the computer has been left alone for a while, pixel snow or one of the
# ASCII scenes (videos in /usr/share/airly/screensaver) covers every screen, like a Mac's screen
# saver, with the song playing and its lyrics; any key, click or movement of the pointer ends it.
# At run time it also needs Qt Multimedia's QML module, Plasma's MPRIS module and org.airlyos.shell.
cmake_minimum_required(VERSION 3.25)
project(airly-screensaver VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Quick DBus)
find_package(KF6 6.0 REQUIRED COMPONENTS Config CoreAddons DBusAddons IdleTime)
qt_policy(SET QTP0001 NEW)

qt_add_executable(airly-screensaver src/main.cpp)
# The generated QML type registration includes saver.h and pixelsnow.h by name.
target_include_directories(airly-screensaver PRIVATE src)
qt_add_qml_module(airly-screensaver
    URI org.airlyos.screensaver
    VERSION 1.0
    SOURCES src/saver.h src/saver.cpp src/pixelsnow.h src/pixelsnow.cpp
    QML_FILES src/qml/Main.qml src/qml/SaverWindow.qml src/qml/Snow.qml src/qml/Scenes.qml src/qml/NowPlaying.qml
)
target_link_libraries(airly-screensaver PRIVATE
    Qt6::Quick Qt6::DBus
    KF6::ConfigCore KF6::CoreAddons KF6::DBusAddons KF6::IdleTime
)

install(TARGETS airly-screensaver ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
install(FILES org.airlyos.screensaver.desktop DESTINATION ${KDE_INSTALL_APPDIR})
install(FILES airly-screensaver.service DESTINATION ${KDE_INSTALL_SYSTEMDUSERUNITDIR})
install(FILES airlyscreensaverrc DESTINATION ${KDE_INSTALL_CONFDIR})
