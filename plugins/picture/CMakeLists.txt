cmake_minimum_required(VERSION 3.25)
project(rekta-shell-picture LANGUAGES CXX)

find_package(ECM 6.0 REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

find_package(Qt6 REQUIRED COMPONENTS Gui Qml Quick)
qt_standard_project_setup(REQUIRES 6.8)

qt_add_qml_module(rektashellpicture
    URI RektaShell.Picture
    PLUGIN_TARGET rektashellpicture
    SOURCES ground.cpp ground.h groundcheck.cpp groundcheck.h groundimages.cpp groundimages.h picturefile.cpp picturefile.h
)
target_link_libraries(rektashellpicture PRIVATE Qt6::Gui Qt6::Quick)

set(module_dir ${KDE_INSTALL_QMLDIR}/RektaShell/Picture)
qt_query_qml_module(rektashellpicture QMLDIR qmldir TYPEINFO typeinfo)
install(TARGETS rektashellpicture LIBRARY DESTINATION ${module_dir})
install(FILES ${qmldir} ${typeinfo} DESTINATION ${module_dir})
