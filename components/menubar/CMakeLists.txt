# Airly Menu: the Airly menu and the front app's name, at the left of the menu bar.
cmake_minimum_required(VERSION 3.25)
project(airly-menubar VERSION 0.1 LANGUAGES NONE)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

install(DIRECTORY package/ DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.airlyos.menubar)
# The menu bar's spaces (see spacer/contents/ui/main.qml).
install(DIRECTORY spacer/ DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.airlyos.spacer)
