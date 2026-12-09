# Vanguard Welcome Center: KDE's Welcome Center (plasma-welcome) with vanguard.patch applied.
#
# Its pages are compiled into the program, so files on disk can't replace them. This builds KDE's
# released source with the patch and installs only the program, to libexec/vanguard;
# build_files/build.sh then puts it in place of Fedora's /usr/bin/plasma-welcome. Everything else
# (translations, the desktop file, the KDED module) stays Fedora's.
cmake_minimum_required(VERSION 3.25)
project(vanguard-welcome VERSION 0.1 LANGUAGES NONE)

# Keep in step with the plasma-welcome package of the base image (build.sh warns when they differ).
set(WELCOME_VERSION 6.8.4)
set(WELCOME_SHA256 a43d993714286822abaa76827dd359c7db00342caa61b88bc9e9f18515d5c75b)

set(archive "${CMAKE_BINARY_DIR}/plasma-welcome-${WELCOME_VERSION}.tar.xz")
set(source "${CMAKE_BINARY_DIR}/plasma-welcome-${WELCOME_VERSION}")
set(build "${CMAKE_BINARY_DIR}/plasma-welcome-build")

if(NOT EXISTS "${source}/.vanguard-patched")
    file(DOWNLOAD
        "https://download.kde.org/stable/plasma/${WELCOME_VERSION}/plasma-welcome-${WELCOME_VERSION}.tar.xz"
        "${archive}"
        EXPECTED_HASH SHA256=${WELCOME_SHA256}
        TLS_VERIFY ON)
    file(REMOVE_RECURSE "${source}")
    file(ARCHIVE_EXTRACT INPUT "${archive}" DESTINATION "${CMAKE_BINARY_DIR}")
    execute_process(
        COMMAND patch -p1 --forward -i "${CMAKE_CURRENT_SOURCE_DIR}/vanguard.patch"
        WORKING_DIRECTORY "${source}"
        COMMAND_ERROR_IS_FATAL ANY)
    file(TOUCH "${source}/.vanguard-patched")
endif()

execute_process(
    COMMAND "${CMAKE_COMMAND}" -S "${source}" -B "${build}" -G "${CMAKE_GENERATOR}"
            -DCMAKE_BUILD_TYPE=Release
            -DCMAKE_INSTALL_PREFIX=/usr
            -DCMAKE_RUNTIME_OUTPUT_DIRECTORY=${build}/bin
            -DBUILD_TESTING=OFF
    COMMAND_ERROR_IS_FATAL ANY)

add_custom_target(plasma-welcome ALL
    COMMAND "${CMAKE_COMMAND}" --build "${build}" --target plasma-welcome
    BYPRODUCTS "${build}/bin/plasma-welcome"
    USES_TERMINAL
    VERBATIM)

install(PROGRAMS "${build}/bin/plasma-welcome" DESTINATION libexec/vanguard)
