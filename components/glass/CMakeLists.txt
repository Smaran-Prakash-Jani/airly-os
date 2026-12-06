cmake_minimum_required(VERSION 3.20)

project(vanguard-glass VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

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

find_package(Qt6 ${QT_MIN_VERSION} CONFIG REQUIRED COMPONENTS Core DBus Gui OpenGL Widgets)
find_package(KF6 ${KF_MIN_VERSION} REQUIRED COMPONENTS Config ConfigWidgets CoreAddons WindowSystem)
find_package(KDecoration3 REQUIRED)
find_package(KWin REQUIRED COMPONENTS kwineffects)
find_package(epoxy REQUIRED)
find_package(XCB REQUIRED COMPONENTS XCB)

if(KWin_VERSION VERSION_LESS 6.8 OR KWin_VERSION VERSION_GREATER_EQUAL 6.9)
    message(WARNING "Vanguard Glass is written for KWin 6.8; found ${KWin_VERSION}.")
endif()

# KWin's factory macro wraps K_PLUGIN_FACTORY_WITH_JSON; tell AutoMoc so the plugin metadata is embedded.
list(APPEND CMAKE_AUTOMOC_MACRO_NAMES "KWIN_EFFECT_FACTORY_SUPPORTED_ENABLED")

set(glass_SOURCES
    src/glass.cpp
    src/main.cpp
    src/glass.qrc
)
kconfig_add_kcfg_files(glass_SOURCES src/glassconfig.kcfgc)

add_library(vanguard_glass MODULE ${glass_SOURCES})
target_link_libraries(vanguard_glass PRIVATE
    KWin::kwin
    KF6::ConfigGui
    KDecoration3::KDecoration
    Qt6::DBus
    ${XCB_LIBRARIES}
)
target_compile_options(vanguard_glass PRIVATE -Wall -Wextra)

install(TARGETS vanguard_glass DESTINATION ${KDE_INSTALL_PLUGINDIR}/kwin/effects/plugins)

feature_summary(WHAT ALL FATAL_ON_MISSING_REQUIRED_PACKAGES)
