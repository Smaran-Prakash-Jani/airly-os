# Airly Camera: the camera, with Photo Booth-like effects (Polaroid, Warm, Comic, Thermal,
# Fisheye...), 4-Up sheets, a countdown and videos. Photos go to Pictures/Camera, videos to
# Videos/Camera. At run time it needs Qt Multimedia's QML module and Kirigami.
cmake_minimum_required(VERSION 3.25)
project(airly-camera VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Quick DBus ShaderTools)
qt_policy(SET QTP0001 NEW)

qt_add_executable(airly-camera src/main.cpp)
# The generated QML type registration includes camerafiles.h by name.
target_include_directories(airly-camera PRIVATE src)
set_source_files_properties(src/qml/Effects.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(airly-camera
    URI org.airlyos.camera
    VERSION 1.0
    SOURCES src/camerafiles.h src/camerafiles.cpp
    QML_FILES src/qml/Main.qml src/qml/EffectView.qml src/qml/Effects.qml
)
# Every effect in one shader, compiled for Qt Quick: qrc:/airly-camera/shaders/effects.frag.qsb
qt_add_shaders(airly-camera "airly-camera-shaders"
    PRECOMPILE
    OPTIMIZED
    PREFIX "/airly-camera"
    BASE src
    FILES src/shaders/effects.frag
)
target_link_libraries(airly-camera PRIVATE Qt6::Widgets Qt6::Quick Qt6::DBus)

install(TARGETS airly-camera ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
install(FILES org.airlyos.camera.desktop DESTINATION ${KDE_INSTALL_APPDIR})
