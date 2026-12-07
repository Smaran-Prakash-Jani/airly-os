# Vanguard Search: the magnifier in the menu bar, like Spotlight. It opens KRunner, and Plasma
# hands it the Meta key (and Alt+F1), so tapping Meta opens search, like Command-Space.
cmake_minimum_required(VERSION 3.25)
project(vanguard-search VERSION 0.1 LANGUAGES NONE)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

install(DIRECTORY package/ DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.vanguard.search)
