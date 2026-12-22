# Airly Dock: the dock and Launchpad, a standalone part of the Airly OS session.
cmake_minimum_required(VERSION 3.25)
project(airly-dock VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Quick DBus)
find_package(KF6 6.0 REQUIRED COMPONENTS Config CoreAddons DBusAddons GlobalAccel IconThemes Service KIO WindowSystem)
qt_policy(SET QTP0001 NEW)

qt_add_executable(airly-dock src/main.cpp)
# The generated QML type registration includes dock.h and apps.h by name.
target_include_directories(airly-dock PRIVATE src)
qt_add_qml_module(airly-dock
    URI org.airlyos.dock
    VERSION 1.0
    SOURCES src/dock.h src/dock.cpp src/apps.h src/apps.cpp src/iconstyle.h src/iconstyle.cpp
    QML_FILES src/qml/Main.qml src/qml/DockItem.qml src/qml/Launchpad.qml src/qml/Stack.qml src/qml/EmptyTrashDialog.qml src/qml/Thumbnail.qml src/qml/FullScreenTitle.qml src/qml/Notch.qml src/qml/LowBattery.qml src/qml/NotchHello.qml src/qml/NotchTasks.qml
)
target_link_libraries(airly-dock PRIVATE
    Qt6::Quick Qt6::DBus
    KF6::ConfigCore KF6::CoreAddons KF6::DBusAddons KF6::GlobalAccel KF6::IconThemes KF6::Service KF6::KIOCore KF6::KIOGui KF6::WindowSystem
)

install(TARGETS airly-dock ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
install(FILES org.airlyos.dock.desktop org.airlyos.launchpad.desktop DESTINATION ${KDE_INSTALL_APPDIR})
install(FILES airly-dock.service DESTINATION ${KDE_INSTALL_SYSTEMDUSERUNITDIR})
install(FILES airlydockrc DESTINATION ${KDE_INSTALL_CONFDIR})
