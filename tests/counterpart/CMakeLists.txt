cmake_minimum_required(VERSION 3.25)
project(rekta-shell-test-counterparts LANGUAGES C CXX)

find_package(Qt6 REQUIRED COMPONENTS DBus Gui Qml Quick)
qt_standard_project_setup(REQUIRES 6.8)
set(CMAKE_CXX_STANDARD 20)

qt_add_qml_module(dbuscounterpart
    URI DBusCounterpart
    PLUGIN_TARGET dbuscounterpart
    SOURCES accessiblenodes.cpp accessiblenodes.h counterpart.cpp counterpart.h fakenetworkmanager.cpp fakenetworkmanager.h
        filefixture.cpp filefixture.h systemstats.cpp systemstats.h
)
target_link_libraries(dbuscounterpart PRIVATE Qt6::DBus Qt6::Gui Qt6::Quick)

set(module_dir ${CMAKE_INSTALL_LIBDIR}/qt-6/qml/DBusCounterpart)
qt_query_qml_module(dbuscounterpart QMLDIR qmldir TYPEINFO typeinfo)
install(TARGETS dbuscounterpart LIBRARY DESTINATION ${module_dir})
install(FILES ${qmldir} ${typeinfo} DESTINATION ${module_dir})

# The other end of the Wayland connection for the tests of RektaShell.Clipboard.
find_package(PkgConfig REQUIRED)
pkg_check_modules(WAYLAND_SERVER REQUIRED IMPORTED_TARGET wayland-server)
pkg_get_variable(WAYLAND_PROTOCOLS_DIR wayland-protocols pkgdatadir)
find_program(WAYLAND_SCANNER wayland-scanner REQUIRED)
set(protocol_xml ${WAYLAND_PROTOCOLS_DIR}/staging/ext-data-control/ext-data-control-v1.xml)
set(protocol_header ${CMAKE_CURRENT_BINARY_DIR}/ext-data-control-v1-server-protocol.h)
set(protocol_code ${CMAKE_CURRENT_BINARY_DIR}/ext-data-control-v1-protocol.c)
add_custom_command(OUTPUT ${protocol_header}
    COMMAND ${WAYLAND_SCANNER} server-header ${protocol_xml} ${protocol_header} DEPENDS ${protocol_xml})
add_custom_command(OUTPUT ${protocol_code}
    COMMAND ${WAYLAND_SCANNER} private-code ${protocol_xml} ${protocol_code} DEPENDS ${protocol_xml})

qt_add_qml_module(clipboardcompositor
    URI ClipboardCompositor
    PLUGIN_TARGET clipboardcompositor
    OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/ClipboardCompositor
    SOURCES clipboardcompositor.cpp clipboardcompositor.h ${protocol_header} ${protocol_code}
)
target_include_directories(clipboardcompositor PRIVATE ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(clipboardcompositor PRIVATE PkgConfig::WAYLAND_SERVER)

set(module_dir ${CMAKE_INSTALL_LIBDIR}/qt-6/qml/ClipboardCompositor)
qt_query_qml_module(clipboardcompositor QMLDIR qmldir TYPEINFO typeinfo)
install(TARGETS clipboardcompositor LIBRARY DESTINATION ${module_dir})
install(FILES ${qmldir} ${typeinfo} DESTINATION ${module_dir})
