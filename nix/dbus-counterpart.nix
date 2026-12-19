{
  stdenv,
  cmake,
  pkg-config,
  wayland,
  wayland-protocols,
  wayland-scanner,
  kdePackages,
}:

# The tests' other ends, the QML modules DBusCounterpart (the bus) and ClipboardCompositor (a Wayland compositor that
# speaks only the clipboard protocol), built with the same Qt as the shell's modules.
stdenv.mkDerivation {
  pname = "rekta-shell-dbus-counterpart";
  version = "0.1.0";

  src = ../tests/counterpart;

  nativeBuildInputs = [
    cmake
    pkg-config
    wayland-scanner
  ];
  buildInputs = [
    kdePackages.qtbase
    kdePackages.qtdeclarative
    wayland
    wayland-protocols
  ];
  dontWrapQtApps = true;
}
