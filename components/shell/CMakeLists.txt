# Vanguard Shell: QML helpers for the desktop's own parts (Plasma widgets, the dock).
#  - GlassArea: marks a rounded part of its window as glass; several make separate glass pieces.
#  - ThemeOverride: gives an item (and what's inside it) its own text colour, say a whole panel.
#  - WallpaperTone: how bright the wallpaper is under the menu bar, so its text can follow.
cmake_minimum_required(VERSION 3.25)
project(vanguard-shell VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
include(ECMQmlModule)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Quick)
find_package(KF6 6.0 REQUIRED COMPONENTS Config CoreAddons WindowSystem Kirigami)

ecm_add_qml_module(vanguardshell URI "org.vanguard.shell" GENERATE_PLUGIN_SOURCE)
target_sources(vanguardshell PRIVATE
    src/glassarea.h src/glassarea.cpp
    src/themeoverride.h src/themeoverride.cpp
    src/wallpapertone.h src/wallpapertone.cpp
)
# The generated type registrations include each header by its bare name.
target_include_directories(vanguardshell PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(vanguardshell PRIVATE
    Qt6::Quick KF6::ConfigCore KF6::CoreAddons KF6::WindowSystem KF6::KirigamiPlatform
)
ecm_finalize_qml_module(vanguardshell DESTINATION ${KDE_INSTALL_QMLDIR})
