# Vanguard Runner: the running cat in the menu bar. It runs faster the busier the processor is,
# and its menu shows processor, memory, storage and network use.
cmake_minimum_required(VERSION 3.25)
project(vanguard-runner VERSION 0.1 LANGUAGES NONE)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

install(DIRECTORY package/ DESTINATION ${KDE_INSTALL_DATADIR}/plasma/plasmoids/org.vanguard.runner)
