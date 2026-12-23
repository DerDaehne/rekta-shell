cmake_minimum_required(VERSION 3.25)
project(rekta-shell-pace LANGUAGES CXX)

find_package(ECM 6.0 REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

find_package(Qt6 REQUIRED COMPONENTS Gui Qml Quick QuickPrivate)
qt_standard_project_setup(REQUIRES 6.8)

qt_add_qml_module(rektashellpace
    URI RektaShell.Pace
    PLUGIN_TARGET rektashellpace
    SOURCES beat.h framepace.cpp framepace.h
)
target_link_libraries(rektashellpace PRIVATE Qt6::Gui Qt6::Quick Qt6::QuickPrivate)

set(module_dir ${KDE_INSTALL_QMLDIR}/RektaShell/Pace)
qt_query_qml_module(rektashellpace QMLDIR qmldir TYPEINFO typeinfo)
install(TARGETS rektashellpace LIBRARY DESTINATION ${module_dir})
install(FILES ${qmldir} ${typeinfo} DESTINATION ${module_dir})
