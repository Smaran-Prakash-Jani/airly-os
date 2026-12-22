# Airly Shell: QML helpers for the desktop's own parts (Plasma widgets, the dock).
#  - GlassArea: marks a rounded part of its window as glass; several make separate glass pieces.
#  - ThemeOverride: gives an item (and what's inside it) its own text colour, say a whole panel.
#  - WallpaperTone: how bright the wallpaper is under the menu bar, so its text can follow.
#  - FocusWatch: whether one of the shell's popups or menus has the keyboard.
#  - InputMask: only part of a window takes the pointer (the notification banners).
#  - OnePanel: only one panel or menu of the menu bar open at a time.
#  - CameraWatch: whether an app has a camera open (the notch's red light).
#  - MicrophoneWatch: whether an app is listening to a microphone (the same light).
#  - NotchFace: the notch's dot-matrix face, also shown in Settings to choose its eyes.
#  - Desk: one for all: whether an app is in front or full screen, and the picture's tone.
#  - Lyrics: the playing song's lyrics, line by line in time (the notch, the screen saver).
cmake_minimum_required(VERSION 3.25)
project(airly-shell VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
include(ECMQmlModule)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Quick Network)
find_package(KF6 6.0 REQUIRED COMPONENTS Config CoreAddons WindowSystem Kirigami)
find_package(KF6PulseAudioQt REQUIRED)

ecm_add_qml_module(airlyshell URI "org.airlyos.shell" GENERATE_PLUGIN_SOURCE)
target_sources(airlyshell PRIVATE
    src/glassarea.h src/glassarea.cpp
    src/themeoverride.h src/themeoverride.cpp
    src/wallpapertone.h src/wallpapertone.cpp
    src/focuswatch.h src/focuswatch.cpp
    src/inputmask.h src/inputmask.cpp
    src/onepanel.h src/onepanel.cpp
    src/camerawatch.h src/camerawatch.cpp
    src/microphonewatch.h src/microphonewatch.cpp
    src/lyrics.h src/lyrics.cpp
)
set_source_files_properties(src/Desk.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
ecm_target_qml_sources(airlyshell SOURCES src/NotchFace.qml src/Desk.qml)
# The generated type registrations include each header by its bare name.
target_include_directories(airlyshell PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(airlyshell PRIVATE
    Qt6::Quick Qt6::Network KF6::ConfigCore KF6::CoreAddons KF6::WindowSystem KF6::KirigamiPlatform
    KF6::PulseAudioQt
)
ecm_finalize_qml_module(airlyshell DESTINATION ${KDE_INSTALL_QMLDIR})
