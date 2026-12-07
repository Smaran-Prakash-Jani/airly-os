cmake_minimum_required(VERSION 3.20)

project(vanguard-gestures VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE "Release" CACHE STRING "Build type" FORCE)
endif()

set(QT_MIN_VERSION "6.8.0")
set(KF_MIN_VERSION "6.10.0")

find_package(ECM ${KF_MIN_VERSION} REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${CMAKE_MODULE_PATH} ${ECM_MODULE_PATH})

include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
include(FeatureSummary)

find_package(Qt6 ${QT_MIN_VERSION} CONFIG REQUIRED COMPONENTS Core DBus Gui Qml Quick)
find_package(KF6 ${KF_MIN_VERSION} REQUIRED COMPONENTS Config CoreAddons I18n KCMUtils)

add_definitions(-DTRANSLATION_DOMAIN=\"kcm_vanguard_gestures\")

# The Trackpad Gestures page in System Settings. The gestures themselves are KWin script
# vanguard-gestures (system_files/usr/share/kwin/scripts), which reads what this page saves.
kcmutils_add_qml_kcm(kcm_vanguard_gestures SOURCES gestures.cpp gestures.h)

target_link_libraries(kcm_vanguard_gestures PRIVATE
    Qt6::DBus
    Qt6::Quick
    KF6::ConfigGui
    KF6::CoreAddons
    KF6::I18n
    KF6::KCMUtilsQuick
)
target_compile_options(kcm_vanguard_gestures PRIVATE -Wall -Wextra)

feature_summary(WHAT ALL FATAL_ON_MISSING_REQUIRED_PACKAGES)
