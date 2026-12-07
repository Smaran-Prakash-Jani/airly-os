# Vanguard Control Centre: the menu-bar panel with Wi-Fi, Bluetooth, Focus, Dark Mode, display,
# sound and what is playing.
cmake_minimum_required(VERSION 3.25)
project(vanguard-controlcentre VERSION 0.1 LANGUAGES NONE)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

install(DIRECTORY package/ DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.vanguard.controlcentre)
