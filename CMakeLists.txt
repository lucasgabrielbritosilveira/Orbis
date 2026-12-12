cmake_minimum_required(VERSION 3.22)
project(OrbisEqualizer VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(CMAKE_AUTOMOC ON)

set(QT_MIN_VERSION "6.6.0")
set(KF_MIN_VERSION "6.0.0")

find_package(ECM ${KF_MIN_VERSION} REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})

include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)

find_package(Qt6 ${QT_MIN_VERSION} REQUIRED COMPONENTS Core Qml)
find_package(PkgConfig REQUIRED)

pkg_check_modules(PIPEWIRE REQUIRED IMPORTED_TARGET libpipewire-0.3)

set(QML_OUTPUT_DIR "${CMAKE_CURRENT_BINARY_DIR}/qml")

qt6_add_qml_module(orbisequalizer_backend
    URI "org.kde.orbisequalizer"
    VERSION 1.0
    OUTPUT_DIRECTORY "${QML_OUTPUT_DIR}/org/kde/orbisequalizer"
    SOURCES
        backend/include/backend_manager.h
        backend/src/backend_manager.cpp
)

target_include_directories(orbisequalizer_backend
    PUBLIC
        ${CMAKE_CURRENT_SOURCE_DIR}/backend/include
)

target_link_libraries(orbisequalizer_backend
    PRIVATE
        Qt6::Core
        Qt6::Qml
        PkgConfig::PIPEWIRE
)

set(_orbis_qml_install_dir
    "${KDE_INSTALL_QMLDIR}/org/kde/orbisequalizer"
)

set_target_properties(orbisequalizer_backend PROPERTIES
    INSTALL_RPATH "$ORIGIN"
)

if(TARGET orbisequalizer_backendplugin)
    set_target_properties(orbisequalizer_backendplugin PROPERTIES
        PREFIX "lib"
        LIBRARY_OUTPUT_DIRECTORY "${QML_OUTPUT_DIR}/org/kde/orbisequalizer"
        INSTALL_RPATH "$ORIGIN"
    )

    install(TARGETS
        orbisequalizer_backend
        orbisequalizer_backendplugin
        LIBRARY DESTINATION "${_orbis_qml_install_dir}"
    )
else()
    message(FATAL_ERROR
        "Qt did not create the orbisequalizer_backendplugin target. "
        "Check the QML module configuration."
    )
endif()

install(
    DIRECTORY "${QML_OUTPUT_DIR}/org/kde/orbisequalizer/"
    DESTINATION "${_orbis_qml_install_dir}"
    FILES_MATCHING
        PATTERN "qmldir"
        PATTERN "*.qmltypes"
)
