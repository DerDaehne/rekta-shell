cmake_minimum_required(VERSION 3.25)
project(rekta-shell-notices LANGUAGES CXX)

find_package(ECM 6.0 REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

find_package(Qt6 REQUIRED COMPONENTS Gui Qml)
# KWaylandExtras::xdgActivationToken
find_package(KF6WindowSystem 6.19 REQUIRED)
qt_standard_project_setup(REQUIRES 6.8)

qt_add_qml_module(rektashellnotices
    URI RektaShell.Notices
    PLUGIN_TARGET rektashellnotices
    SOURCES activationtokens.cpp activationtokens.h noticefolder.cpp noticefolder.h
)
target_link_libraries(rektashellnotices PRIVATE Qt6::Gui KF6::WindowSystem)

set(module_dir ${KDE_INSTALL_QMLDIR}/RektaShell/Notices)
qt_query_qml_module(rektashellnotices QMLDIR qmldir TYPEINFO typeinfo)
install(TARGETS rektashellnotices LIBRARY DESTINATION ${module_dir})
install(FILES ${qmldir} ${typeinfo} DESTINATION ${module_dir})
