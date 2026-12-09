cmake_minimum_required(VERSION 3.25)
project(vanguard-widgets VERSION 0.1 LANGUAGES NONE)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

# Desktop widgets like a Mac's: a clock, a calendar, a system monitor, the weather and photos, each on a
# glass card. Plain QML packages; each has its own copy of Card.qml and Recede.qml.
foreach(widget clock calendar system weather photos)
    install(DIRECTORY ${widget}/ DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.vanguard.widget.${widget})
endforeach()
