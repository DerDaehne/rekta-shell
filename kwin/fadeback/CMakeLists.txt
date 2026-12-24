cmake_minimum_required(VERSION 3.25)
project(rekta-fadeback LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_AUTOMOC ON)
# The factory macro declares the plugin's Q_OBJECT class.
list(APPEND CMAKE_AUTOMOC_MACRO_NAMES KWIN_EFFECT_FACTORY)

find_package(ECM 6.0 REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

# KWin links these without looking for them itself.
find_package(Qt6 REQUIRED COMPONENTS DBus Qml Widgets)
find_package(KWin REQUIRED)

# The effect uses KWin's internal headers, which change with every Plasma release.
set(expected_kwin_series 6.8)
string(REGEX MATCH "^[0-9]+\\.[0-9]+" kwin_series "${KWin_VERSION}")
if(NOT kwin_series STREQUAL expected_kwin_series)
    message(FATAL_ERROR "rekta-fadeback needs KWin ${expected_kwin_series}.x, but found KWin ${KWin_VERSION}")
endif()

# KWin knows a plugin by its file name.
add_library(rekta-fadeback MODULE fadeback.cpp seethrough.cpp blurbehind.cpp)
set_target_properties(rekta-fadeback PROPERTIES PREFIX "")
target_include_directories(rekta-fadeback PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/..)
qt_add_resources(rekta-fadeback rekta_fadeback_shaders PREFIX /rekta-fadeback
    FILES shaders/blur.vert shaders/down.frag shaders/up.frag)
# REKTA_VERSION comes from the project around it, the spec's version as the shell's starter has it.
target_compile_definitions(rekta-fadeback PRIVATE KPLUGINFACTORY_PLUGIN_CLASS_INTERNAL_NAME=rekta_fadeback_factory
    REKTA_VERSION="${REKTA_VERSION}")
target_link_libraries(rekta-fadeback PRIVATE KWin::kwin Qt6::Qml Qt6::Widgets)
install(TARGETS rekta-fadeback DESTINATION ${KDE_INSTALL_LIBDIR}/rekta-kwin/plugins/kwin/effects/plugins)
