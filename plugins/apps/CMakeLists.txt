cmake_minimum_required(VERSION 3.25)
project(rekta-shell-apps LANGUAGES CXX)

find_package(ECM 6.0 REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

find_package(Qt6 REQUIRED COMPONENTS Qml)
qt_standard_project_setup(REQUIRES 6.8)

qt_add_qml_module(rektashellapps
    URI RektaShell.Apps
    PLUGIN_TARGET rektashellapps
    SOURCES appentries.cpp appentries.h desktopfile.cpp desktopfile.h scan.cpp scan.h
)

set(module_dir ${KDE_INSTALL_QMLDIR}/RektaShell/Apps)
qt_query_qml_module(rektashellapps QMLDIR qmldir TYPEINFO typeinfo)
install(TARGETS rektashellapps LIBRARY DESTINATION ${module_dir})
install(FILES ${qmldir} ${typeinfo} DESTINATION ${module_dir})
