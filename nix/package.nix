{
  lib,
  stdenv,
  cmake,
  makeWrapper,
  quickshell,
  kdePackages,
  pkg-config,
  wayland,
  wayland-protocols,
  wayland-scanner,
  libcanberra-gtk3,
  coreutils,
  gnugrep,
  # Settings from the Nix configuration, which the shell takes as its defaults; the user's settings.json wins over them.
  defaults ? { },
  # The tiling option: null leaves it out, a set switches Krohnkite on in the rekta session with these [Script-krohnkite] keys.
  tiling ? null,
}:

# The QML is written against Quickshell 0.3; a new minor or major must be adopted on purpose.
assert lib.assertMsg (
  lib.versions.majorMinor quickshell.version == "0.3"
) "rekta-shell needs Quickshell 0.3.x, but nixpkgs provides ${quickshell.version}";

let
  plasma-workspace = kdePackages.plasma-workspace;
  # Quickshell loads the shell's modules into its own process, so they must link the same Qt.
  qtLibraries = [
    kdePackages.qtbase
    kdePackages.qtdeclarative
  ];
  sameQt = lib.all (qtLibrary: lib.elem (lib.getDev qtLibrary) quickshell.buildInputs) qtLibraries;
  defaultsFile = "${placeholder "out"}/share/rekta-shell/defaults.json";
  imageFormats = "${kdePackages.qtimageformats}/lib/qt-6/plugins";
  # KWindowSystem's part for Wayland, which asks for the activation token a notification's action sends along.
  windowSystem = "${kdePackages.kwindowsystem}/lib/qt-6/plugins";
  # KConfig reads a backslash as an escape and a line as one entry.
  krohnkiteSettings =
    settings:
    lib.generators.toINI {
      mkKeyValue = lib.generators.mkKeyValueDefault {
        mkValueString =
          value:
          lib.replaceStrings [ "\\" "\n" ] [ "\\\\" "\\n" ] (lib.generators.mkValueStringDefault { } value);
      } "=";
    } { Script-krohnkite = settings; };
in
assert lib.assertMsg sameQt
  "rekta-shell's modules are built against another Qt than Quickshell ${quickshell.version}";
stdenv.mkDerivation (finalAttrs: {
  pname = "rekta-shell";
  version = (import ./version.nix { inherit lib; }).tag;

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../CMakeLists.txt
      ../packaging/version.sh
      ../packaging/fedora/rekta-shell.spec
      ../shell
      ../session
      ../settings
      ../kwin
      ../lockscreen
      ../sounds
      ../splash
      ../plugins/apps
      ../plugins/clipboard
      ../plugins/dbus
      ../plugins/notices
      ../plugins/pace
      ../plugins/picture
    ];
  };

  nativeBuildInputs = [
    cmake
    kdePackages.extra-cmake-modules
    makeWrapper
    pkg-config
    wayland-scanner
  ];
  buildInputs = qtLibraries ++ [
    kdePackages.kwin
    kdePackages.kwindowsystem
    wayland
    wayland-protocols
  ];
  dontWrapQtApps = true;

  cmakeFlags = [
    "-DQUICKSHELL=${lib.getExe quickshell}"
    "-DKWIN_WAYLAND_WRAPPER=${kdePackages.kwin}/bin/kwin_wayland_wrapper"
    "-DKDED6=${kdePackages.kded}/bin/kded6"
    "-DKSPLASHQML=${plasma-workspace}/bin/ksplashqml"
    "-DSTARTPLASMA_WAYLAND=${plasma-workspace}/bin/startplasma-wayland"
    "-DPLASMA_DBUS_RUN_SESSION_IF_NEEDED=${plasma-workspace}/libexec/plasma-dbus-run-session-if-needed"
  ]
  ++ lib.optional (defaults != { }) "-DREKTA_DEFAULTS_FILE=${defaultsFile}";

  # The compiled modules, built apart; empty compiles them in this build.
  rektaModules = finalAttrs.passthru.modules;

  # The ECM hook sets the user units' directory under share, where NixOS does not look for units of systemd.packages.
  preConfigure = ''
    appendToVar cmakeFlags "-DKDE_INSTALL_SYSTEMDUSERUNITDIR=${placeholder "out"}/lib/systemd/user"
    if [ -n "$rektaModules" ]; then
      appendToVar cmakeFlags "-DREKTA_MODULES_DIR=$rektaModules"
    fi
  '';

  postInstall = ''
    ${lib.optionalString (defaults != { }) ''
      echo ${lib.escapeShellArg (builtins.toJSON defaults)} > ${defaultsFile}
    ''}
    ${lib.optionalString (tiling != null) ''
      install -Dm644 ${../kwin/tiling/kwinrc} $out/share/rekta-kwin/kwin-tiling/kwinrc
      echo ${lib.escapeShellArg (krohnkiteSettings tiling)} >> $out/share/rekta-kwin/kwin-tiling/kwinrc
    ''}
    # Only this wrapper lets the shell start apps for real; run from a checkout it only logs them. Qt reads the picture of
    # the ground "sky", a WebP, only through the plugin of qtimageformats, which Quickshell does not bring.
    wrapProgram $out/bin/rekta-shell \
      --prefix QML_IMPORT_PATH : "$out/lib/qt-6/qml:${plasma-workspace}/lib/qt-6/qml:${kdePackages.kpipewire}/lib/qt-6/qml" \
      --prefix QT_PLUGIN_PATH : ${imageFormats} \
      --prefix QT_PLUGIN_PATH : ${windowSystem} \
      --prefix PATH : ${kdePackages.libkscreen}/bin:${libcanberra-gtk3}/bin:${coreutils}/bin:${gnugrep}/bin
    wrapProgram $out/bin/rekta-settings \
      --prefix QML_IMPORT_PATH : "$out/lib/qt-6/qml:${plasma-workspace}/lib/qt-6/qml" \
      --prefix QT_PLUGIN_PATH : ${imageFormats}
  '';

  passthru = {
    inherit quickshell;
    providedSessions = [ "rekta" ];
    # The package without what its options change, so every variant takes the same build of the C++. An override of
    # the package, patches and sources included, reaches it too.
    modules = finalAttrs.finalPackage.overrideAttrs (old: {
      # As long as "rekta-shell": patchelf overwrites the dropped RPATH of $out with filler, so the files stay the same.
      pname = "rekta-parts";
      rektaModules = "";
      cmakeFlags = lib.filter (flag: !lib.hasPrefix "-DREKTA_DEFAULTS_FILE=" flag) old.cmakeFlags ++ [
        "-DREKTA_MODULES_ONLY=ON"
      ];
      postInstall = "";
    });
  };

  meta = {
    description = "Desktop shell for KDE Plasma 6 on Wayland, built with Quickshell after Rekta Design";
    homepage = "https://github.com/DerDaehne/rekta-shell";
    license = lib.licenses.mit;
    mainProgram = "rekta-shell";
    platforms = lib.platforms.linux;
  };
})
