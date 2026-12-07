cmake_minimum_required(VERSION 3.25)
project(vanguard-status VERSION 0.1 LANGUAGES NONE)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

# The menu bar's status items, drawn like a Mac's: battery and network. Each opens a menu.
foreach(item battery network)
    install(DIRECTORY ${item}/ DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.vanguard.status.${item})
endforeach()
