# Vanguard Screen Saver: after the computer has been left alone for a while, pixel snow falls over
# every screen, like a Mac's screen saver; any key, click or movement of the pointer ends it.
cmake_minimum_required(VERSION 3.25)
project(vanguard-screensaver VERSION 0.1 LANGUAGES CXX)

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

qt_add_executable(vanguard-screensaver src/main.cpp)
# The generated QML type registration includes saver.h and pixelsnow.h by name.
target_include_directories(vanguard-screensaver PRIVATE src)
qt_add_qml_module(vanguard-screensaver
    URI org.vanguard.screensaver
    VERSION 1.0
    SOURCES src/saver.h src/saver.cpp src/pixelsnow.h src/pixelsnow.cpp
    QML_FILES src/qml/Main.qml src/qml/SnowWindow.qml
)
target_link_libraries(vanguard-screensaver PRIVATE
    Qt6::Quick Qt6::DBus
    KF6::ConfigCore KF6::CoreAddons KF6::DBusAddons KF6::IdleTime
)

install(TARGETS vanguard-screensaver ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
install(FILES org.vanguard.screensaver.desktop DESTINATION ${KDE_INSTALL_APPDIR})
install(FILES vanguard-screensaver.service DESTINATION ${KDE_INSTALL_SYSTEMDUSERUNITDIR})
install(FILES vanguardscreensaverrc DESTINATION ${KDE_INSTALL_CONFDIR})
