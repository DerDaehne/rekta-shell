cmake_minimum_required(VERSION 3.25)

# The version has one source, the spec's Version (packaging/version.sh); the flake adds its commit outside this build.
execute_process(COMMAND sh ${CMAKE_CURRENT_SOURCE_DIR}/packaging/version.sh base
    OUTPUT_VARIABLE REKTA_VERSION_BASE OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND sh ${CMAKE_CURRENT_SOURCE_DIR}/packaging/version.sh tag
    OUTPUT_VARIABLE REKTA_VERSION_TAG OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
project(rekta-shell VERSION ${REKTA_VERSION_BASE} LANGUAGES CXX)
set(REKTA_VERSION ${REKTA_VERSION_TAG})

find_package(ECM 6.0 REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)

# Programs of other packages, at the places a distribution puts them; a build with its own store paths overrides them.
set(QUICKSHELL quickshell CACHE STRING "Quickshell, as the starter runs it")
set(KWIN_WAYLAND_WRAPPER ${KDE_INSTALL_FULL_BINDIR}/kwin_wayland_wrapper CACHE FILEPATH "KWin's start command")
set(KDED6 ${KDE_INSTALL_FULL_BINDIR}/kded6 CACHE FILEPATH "kded6's start command")
set(KSPLASHQML ${KDE_INSTALL_FULL_BINDIR}/ksplashqml CACHE FILEPATH "ksplashqml, KSplash's start command")
set(STARTPLASMA_WAYLAND ${KDE_INSTALL_FULL_BINDIR}/startplasma-wayland CACHE FILEPATH "Plasma's session start")
set(PLASMA_DBUS_RUN_SESSION_IF_NEEDED ${KDE_INSTALL_FULL_LIBEXECDIR}/plasma-dbus-run-session-if-needed
    CACHE FILEPATH "Plasma's session bus starter")
set(REKTA_DEFAULTS_FILE "" CACHE FILEPATH "Defaults for the shell's settings; empty leaves REKTA_DEFAULTS unset")
option(REKTA_MODULES_ONLY "Build and install the compiled modules and effects alone" OFF)
set(REKTA_MODULES_DIR "" CACHE PATH "An install of REKTA_MODULES_ONLY to take over; empty compiles the modules here")

# The placeholders of session/ and of the two starters, named after what they stand for.
set(REKTA_BIN_DIR ${KDE_INSTALL_FULL_BINDIR})
set(REKTA_LIBEXEC_DIR ${KDE_INSTALL_FULL_LIBEXECDIR})
set(REKTA_SHELL_DIR ${KDE_INSTALL_FULL_DATADIR}/rekta-shell)
set(REKTA_QML_DIR ${KDE_INSTALL_FULL_QMLDIR})
set(REKTA_SETTINGS_DIR ${KDE_INSTALL_FULL_DATADIR}/rekta-settings)
set(REKTA_KWIN_DATA_DIR ${KDE_INSTALL_FULL_DATADIR}/rekta-kwin)
set(REKTA_KWIN_PLUGIN_DIR ${KDE_INSTALL_FULL_LIBDIR}/rekta-kwin/plugins)
set(REKTA_KDED_CONFIG_DIR ${KDE_INSTALL_FULL_DATADIR}/rekta-kded)
set(REKTA_SESSION_CONFIG_DIR ${KDE_INSTALL_FULL_DATADIR}/rekta-session)
set(REKTA_SPLASH_DIR ${KDE_INSTALL_FULL_DATADIR}/rekta-kwin/splash/rekta-splash)
# Starts with a newline and ends a line in the starters, so an unset file leaves no blank line.
set(REKTA_DEFAULTS_EXPORT "")
if(REKTA_DEFAULTS_FILE)
    set(REKTA_DEFAULTS_EXPORT "\nexport REKTA_DEFAULTS=\"${REKTA_DEFAULTS_FILE}\"")
endif()

if(REKTA_MODULES_DIR)
    # A store path is read-only; the directories stay writable for what is installed after them.
    install(DIRECTORY ${REKTA_MODULES_DIR}/lib/ DESTINATION ${KDE_INSTALL_LIBDIR} USE_SOURCE_PERMISSIONS
        DIRECTORY_PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE)
else()
    add_subdirectory(plugins/apps)
    add_subdirectory(plugins/clipboard)
    add_subdirectory(plugins/dbus)
    add_subdirectory(plugins/notices)
    add_subdirectory(plugins/pace)
    add_subdirectory(plugins/picture)
    add_subdirectory(kwin/fadeback)
    add_subdirectory(kwin/metahold)
    add_subdirectory(kwin/reflow)
endif()
if(REKTA_MODULES_ONLY)
    return()
endif()

set(generated ${CMAKE_CURRENT_BINARY_DIR}/generated)
configure_file(session/rekta.desktop ${generated}/rekta.desktop @ONLY)
configure_file(session/rekta-session ${generated}/rekta-session @ONLY)
configure_file(session/rekta-kwin ${generated}/rekta-kwin @ONLY)
configure_file(session/rekta-kded ${generated}/rekta-kded @ONLY)
configure_file(session/rekta-ksplash ${generated}/rekta-ksplash @ONLY)
configure_file(session/rekta-shell.in ${generated}/rekta-shell @ONLY)
configure_file(settings/rekta-settings.in ${generated}/rekta-settings @ONLY)
configure_file(session/systemd/rekta-shell.service ${generated}/rekta-shell.service @ONLY)
configure_file(session/systemd/plasma-kwin_wayland.service.d/rekta-session.conf
    ${generated}/kwin-rekta-session.conf @ONLY)
configure_file(session/systemd/plasma-kded6.service.d/rekta-session.conf
    ${generated}/kded-rekta-session.conf @ONLY)
configure_file(session/systemd/plasma-ksplash.service.d/rekta-session.conf
    ${generated}/ksplash-rekta-session.conf @ONLY)

# KWin's parts live under rekta-kwin, kded's under rekta-kded and what every program of the session reads under
# rekta-session, where only the rekta session looks; nothing goes into share/kwin, etc/xdg or the plugin directory of Qt,
# which every session reads. A sound theme in share/sounds sounds only once it is chosen, which rekta-session does.
install(DIRECTORY shell/ DESTINATION ${KDE_INSTALL_DATADIR}/rekta-shell)
install(DIRECTORY kwin/effects kwin/tabbox DESTINATION ${KDE_INSTALL_DATADIR}/rekta-kwin/kwin)
install(FILES kwin/kwinrc DESTINATION ${KDE_INSTALL_DATADIR}/rekta-kwin/kwin)
install(FILES session/kded5rc DESTINATION ${KDE_INSTALL_DATADIR}/rekta-kded)
install(FILES session/kdeglobals DESTINATION ${KDE_INSTALL_DATADIR}/rekta-session)
install(DIRECTORY sounds/rekta DESTINATION ${KDE_INSTALL_DATADIR}/sounds)
install(DIRECTORY lockscreen/ DESTINATION ${KDE_INSTALL_DATADIR}/rekta-kwin/plasma/shells/rekta-lockscreen)
install(DIRECTORY splash/ DESTINATION ${KDE_INSTALL_DATADIR}/rekta-kwin/splash/rekta-splash)

install(PROGRAMS ${generated}/rekta-shell ${generated}/rekta-settings DESTINATION ${KDE_INSTALL_BINDIR})
install(FILES settings/shell.qml DESTINATION ${KDE_INSTALL_DATADIR}/rekta-settings)
install(FILES settings/rekta-settings.desktop DESTINATION ${KDE_INSTALL_APPDIR})

install(FILES ${generated}/rekta.desktop DESTINATION ${KDE_INSTALL_DATADIR}/wayland-sessions)
install(PROGRAMS ${generated}/rekta-session ${generated}/rekta-kwin ${generated}/rekta-kded ${generated}/rekta-ksplash
    DESTINATION ${KDE_INSTALL_LIBEXECDIR})
install(FILES ${generated}/rekta-shell.service DESTINATION ${KDE_INSTALL_SYSTEMDUSERUNITDIR})
install(FILES ${generated}/kwin-rekta-session.conf
    DESTINATION ${KDE_INSTALL_SYSTEMDUSERUNITDIR}/plasma-kwin_wayland.service.d RENAME rekta-session.conf)
install(FILES ${generated}/kded-rekta-session.conf
    DESTINATION ${KDE_INSTALL_SYSTEMDUSERUNITDIR}/plasma-kded6.service.d RENAME rekta-session.conf)
install(FILES ${generated}/ksplash-rekta-session.conf
    DESTINATION ${KDE_INSTALL_SYSTEMDUSERUNITDIR}/plasma-ksplash.service.d RENAME rekta-session.conf)
install(FILES session/systemd/plasma-plasmashell.service.d/rekta-session.conf
    DESTINATION ${KDE_INSTALL_SYSTEMDUSERUNITDIR}/plasma-plasmashell.service.d)
install(FILES session/systemd/plasma-workspace.target.d/rekta-shell.conf
    DESTINATION ${KDE_INSTALL_SYSTEMDUSERUNITDIR}/plasma-workspace.target.d)
