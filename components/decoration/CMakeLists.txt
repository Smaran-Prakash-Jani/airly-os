# Airly window frames: traffic-light buttons on the left, a centred title, rounded corners
# and a soft shadow. A KWin decoration plugin (KDecoration3).
cmake_minimum_required(VERSION 3.25)
project(airly-decoration VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui DBus)
find_package(KF6 6.0 REQUIRED COMPONENTS CoreAddons)
find_package(KDecoration3 REQUIRED)

add_library(airlydecoration MODULE
    src/plugin.cpp
    src/decoration.cpp
    src/button.cpp
    src/shadow.cpp
)
set_target_properties(airlydecoration PROPERTIES OUTPUT_NAME org.airlyos.decoration)
target_link_libraries(airlydecoration PRIVATE Qt6::Gui Qt6::DBus KF6::CoreAddons KDecoration3::KDecoration)

install(TARGETS airlydecoration DESTINATION ${KDE_INSTALL_PLUGINDIR}/org.kde.kdecoration3)
