# Airly's App Store: KDE's Discover with airly.patch applied.
#
# The patch makes Cancel work at every stage of a download and shows the app list on disk at once,
# refreshing it in the background. This builds KDE's released source with the patch and installs
# the program, its library and the Flatpak part to libexec/airly/store; build_files/build.sh then
# puts them in place of Fedora's. The other parts (system updates, firmware, add-ons), the
# translations and the desktop files stay Fedora's.
cmake_minimum_required(VERSION 3.25)
project(airly-store VERSION 0.1 LANGUAGES NONE)

# Keep in step with the plasma-discover package of the base image (build.sh checks it).
set(STORE_VERSION 6.8.4)
set(STORE_SHA256 b6be40330dcdc09e84ff2597c443801a90f80c2a6ace0d23f7e1b6a7bc16c106)

set(archive "${CMAKE_BINARY_DIR}/discover-${STORE_VERSION}.tar.xz")
set(source "${CMAKE_BINARY_DIR}/discover-${STORE_VERSION}")
set(build "${CMAKE_BINARY_DIR}/discover-build")

if(NOT EXISTS "${source}/.airly-patched")
    # KDE's server sometimes doesn't answer: try a few times before giving up.
    foreach(attempt RANGE 1 5)
        file(DOWNLOAD
            "https://download.kde.org/stable/plasma/${STORE_VERSION}/discover-${STORE_VERSION}.tar.xz"
            "${archive}"
            INACTIVITY_TIMEOUT 30
            STATUS status
            TLS_VERIFY ON)
        list(GET status 0 code)
        if(code EQUAL 0)
            break()
        endif()
        message(STATUS "Download ${attempt} of 5 failed: ${status}")
        execute_process(COMMAND "${CMAKE_COMMAND}" -E sleep 10)
    endforeach()
    file(SHA256 "${archive}" sum)
    if(NOT sum STREQUAL STORE_SHA256)
        message(FATAL_ERROR "discover-${STORE_VERSION}.tar.xz isn't the expected file (${sum})")
    endif()
    file(REMOVE_RECURSE "${source}")
    file(ARCHIVE_EXTRACT INPUT "${archive}" DESTINATION "${CMAKE_BINARY_DIR}")
    execute_process(
        COMMAND patch -p1 --forward -i "${CMAKE_CURRENT_SOURCE_DIR}/airly.patch"
        WORKING_DIRECTORY "${source}"
        COMMAND_ERROR_IS_FATAL ANY)
    file(TOUCH "${source}/.airly-patched")
endif()

execute_process(
    COMMAND "${CMAKE_COMMAND}" -S "${source}" -B "${build}" -G "${CMAKE_GENERATOR}"
            -DCMAKE_BUILD_TYPE=Release
            -DCMAKE_INSTALL_PREFIX=/usr
            -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
            -DBUILD_TESTING=OFF
            -DWITH_KCM=OFF
            -DWITH_NOTIFIER=OFF
            -DBUILD_AppStreamPreviewBackend=OFF
            -DBUILD_PackageKitBackend=OFF
            -DBUILD_SnapBackend=OFF
            -DBUILD_FwupdBackend=OFF
            -DBUILD_RpmOstreeBackend=OFF
            -DBUILD_AlpineApkBackend=OFF
    COMMAND_ERROR_IS_FATAL ANY)

add_custom_target(store ALL
    COMMAND "${CMAKE_COMMAND}" --build "${build}" --target plasma-discover flatpak-backend
    USES_TERMINAL
    VERBATIM)

install(PROGRAMS "${build}/bin/plasma-discover" DESTINATION libexec/airly/store)
install(CODE "
    file(GLOB found LIST_DIRECTORIES false \"${build}/bin/libDiscoverCommon.so*\" \"${build}/bin/discover/flatpak-backend.so\")
    list(LENGTH found count)
    if(count LESS 2)
        message(FATAL_ERROR \"The store's library or Flatpak part is missing: \${found}\")
    endif()
    file(INSTALL \${found} DESTINATION \"\${CMAKE_INSTALL_PREFIX}/libexec/airly/store\" TYPE SHARED_LIBRARY)")
