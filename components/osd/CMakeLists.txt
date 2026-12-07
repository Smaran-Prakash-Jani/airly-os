# Vanguard on-screen display: the small glass panel that shows the volume, brightness and other
# changes under the menu bar, at the right edge, like a Mac. Plasma sets the same properties on
# it as on its own; build_files/build.sh makes Plasma load these files instead of its own copy.
cmake_minimum_required(VERSION 3.25)
project(vanguard-osd VERSION 0.1 LANGUAGES NONE)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

install(FILES Osd.qml OsdItem.qml DESTINATION ${KDE_INSTALL_QMLDIR}/org/kde/plasma/workspace/osd)
