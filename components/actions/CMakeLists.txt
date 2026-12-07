# Vanguard Actions: quick actions in search, like Spotlight's Actions. Type "timer", "screenshot",
# "dark" or "wifi" (or "actions" for all of them) and run it from the results.
cmake_minimum_required(VERSION 3.20)

project(vanguard-actions VERSION 0.1.0 LANGUAGES CXX)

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

find_package(Qt6 ${QT_MIN_VERSION} CONFIG REQUIRED COMPONENTS Core DBus)
find_package(KF6 ${KF_MIN_VERSION} REQUIRED COMPONENTS Config CoreAddons I18n Runner)

add_definitions(-DTRANSLATION_DOMAIN=\"krunner_vanguard_actions\")

kcoreaddons_add_plugin(krunner_vanguard_actions SOURCES actions.cpp INSTALL_NAMESPACE "kf6/krunner")
target_link_libraries(krunner_vanguard_actions PRIVATE
    Qt6::DBus
    KF6::ConfigCore
    KF6::CoreAddons
    KF6::I18n
    KF6::Runner
)
target_compile_options(krunner_vanguard_actions PRIVATE -Wall -Wextra)
