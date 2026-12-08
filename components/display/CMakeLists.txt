cmake_minimum_required(VERSION 3.20)

project(vanguard-display VERSION 0.1.0 LANGUAGES CXX)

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

find_package(Qt6 ${QT_MIN_VERSION} CONFIG REQUIRED COMPONENTS Core Gui Qml Quick)
find_package(KF6 ${KF_MIN_VERSION} REQUIRED COMPONENTS Config CoreAddons I18n KCMUtils)
find_package(PkgConfig REQUIRED)
pkg_check_modules(LCMS2 REQUIRED IMPORTED_TARGET lcms2)

add_definitions(-DTRANSLATION_DOMAIN=\"kcm_vanguard_display\")

# Builds the plugin from display.cpp, kcm_vanguard_display.json and ui/.
kcmutils_add_qml_kcm(kcm_vanguard_display SOURCES display.cpp display.h)

target_link_libraries(kcm_vanguard_display PRIVATE
    Qt6::Quick
    KF6::ConfigCore
    KF6::CoreAddons
    KF6::I18n
    KF6::KCMUtilsQuick
    PkgConfig::LCMS2
)
target_compile_options(kcm_vanguard_display PRIVATE -Wall -Wextra)


feature_summary(WHAT ALL FATAL_ON_MISSING_REQUIRED_PACKAGES)
