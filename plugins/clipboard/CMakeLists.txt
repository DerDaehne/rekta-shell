cmake_minimum_required(VERSION 3.25)
project(rekta-shell-clipboard LANGUAGES C CXX)

find_package(ECM 6.0 REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

find_package(Qt6 REQUIRED COMPONENTS Qml)
qt_standard_project_setup(REQUIRES 6.8)
set(CMAKE_CXX_STANDARD 20)

find_package(PkgConfig REQUIRED)
pkg_check_modules(WAYLAND_CLIENT REQUIRED IMPORTED_TARGET wayland-client)
pkg_get_variable(WAYLAND_PROTOCOLS_DIR wayland-protocols pkgdatadir)
find_program(WAYLAND_SCANNER wayland-scanner REQUIRED)

# The protocol lives in wayland-protocols' staging area from 1.41 on.
set(protocol_xml ${WAYLAND_PROTOCOLS_DIR}/staging/ext-data-control/ext-data-control-v1.xml)
if(NOT EXISTS ${protocol_xml})
    message(FATAL_ERROR "wayland-protocols is too old: ${protocol_xml} is missing (needs 1.41 or newer)")
endif()
set(protocol_header ${CMAKE_CURRENT_BINARY_DIR}/ext-data-control-v1-client-protocol.h)
set(protocol_code ${CMAKE_CURRENT_BINARY_DIR}/ext-data-control-v1-protocol.c)
add_custom_command(OUTPUT ${protocol_header}
    COMMAND ${WAYLAND_SCANNER} client-header ${protocol_xml} ${protocol_header} DEPENDS ${protocol_xml})
add_custom_command(OUTPUT ${protocol_code}
    COMMAND ${WAYLAND_SCANNER} private-code ${protocol_xml} ${protocol_code} DEPENDS ${protocol_xml})

qt_add_qml_module(rektashellclipboard
    URI RektaShell.Clipboard
    PLUGIN_TARGET rektashellclipboard
    SOURCES clipboardhistory.cpp clipboardhistory.h clipboardwatcher.cpp clipboardwatcher.h datacontrol.cpp datacontrol.h ${protocol_header} ${protocol_code}
)
target_include_directories(rektashellclipboard PRIVATE ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(rektashellclipboard PRIVATE PkgConfig::WAYLAND_CLIENT)

set(module_dir ${KDE_INSTALL_QMLDIR}/RektaShell/Clipboard)
qt_query_qml_module(rektashellclipboard QMLDIR qmldir TYPEINFO typeinfo)
install(TARGETS rektashellclipboard LIBRARY DESTINATION ${module_dir})
install(FILES ${qmldir} ${typeinfo} DESTINATION ${module_dir})
