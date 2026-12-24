# Airly Benchmark: measures the desktop, loads the CPU and GPU fully, and writes a report with
# recommended levels. The window runs the engine (engine/airly-benchmark.py, Python's own library
# only), which also works on its own in a terminal. At run time it needs Kirigami's QML module.
cmake_minimum_required(VERSION 3.25)
project(airly-benchmark VERSION 0.1 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Quick)
find_package(Threads REQUIRED)
qt_policy(SET QTP0001 NEW)

qt_add_executable(airly-benchmark src/main.cpp)
# The generated QML type registration includes bench.h by name.
target_include_directories(airly-benchmark PRIVATE src)
qt_add_qml_module(airly-benchmark
    URI org.airlyos.benchmark
    VERSION 1.0
    SOURCES src/bench.h src/bench.cpp
    QML_FILES src/qml/Main.qml
)
target_link_libraries(airly-benchmark PRIVATE Qt6::Widgets Qt6::Quick)

# The load itself. Always optimised, so scores compare between builds.
add_executable(airly-load engine/airly-load.c)
set_target_properties(airly-load PROPERTIES C_STANDARD 11 C_EXTENSIONS ON)
target_compile_options(airly-load PRIVATE -O2)
target_link_libraries(airly-load PRIVATE Threads::Threads m ${CMAKE_DL_LIBS})

set(engine_dir libexec/airly/benchmark)
target_compile_definitions(airly-benchmark PRIVATE ENGINE="${CMAKE_INSTALL_PREFIX}/${engine_dir}/airly-benchmark.py")
install(TARGETS airly-benchmark ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
install(TARGETS airly-load RUNTIME DESTINATION ${engine_dir})
install(PROGRAMS engine/airly-benchmark.py DESTINATION ${engine_dir})
install(FILES engine/animate.js DESTINATION ${engine_dir})
install(FILES org.airlyos.benchmark.desktop DESTINATION ${KDE_INSTALL_APPDIR})
