# Airly Clock: the date and time in the menu bar. A click opens Notification Centre (notifications
# stacked by app, and a calendar); new notifications come in as banners of glass at the top right.
cmake_minimum_required(VERSION 3.25)
project(airly-clock VERSION 0.1 LANGUAGES NONE)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

install(DIRECTORY package/ DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.airlyos.clock)
