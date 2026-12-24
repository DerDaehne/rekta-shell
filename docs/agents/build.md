# Build, packaging and modules

- Quickshell 0.3 (QML) on KWin, KDE Plasma 6, Wayland; a Nix flake. Quickshell
  comes from nixpkgs, so it is built against the same Qt as Plasma; the package
  refuses any Quickshell other than 0.3.x.
- The build is one CMake project at the repository root (ECM `KDEInstallDirs`): it
  builds the DBus, Apps and Picture modules and the KWin effects `rekta-fadeback`, `rekta-metahold` and `rekta-reflow` (only
  against KWin 6.8.x) and installs
  the shell, KWin parts, session files and the two starters, filling the `@…@`
  placeholders with `configure_file(@ONLY)`; other programs' paths are cache
  variables (`QUICKSHELL`, `KWIN_WAYLAND_WRAPPER`, …). The flake builds through it
  and adds only wrappers with store paths and `defaults.json`.
- The C++ (modules and KWin effects) is built once, in `rekta-shell.passthru.modules` (`rekta-parts` in the store): the package with
  `REKTA_MODULES_ONLY=ON`, which no option of the package changes. Every variant (defaults, tiling) takes those files over
  through `REKTA_MODULES_DIR` and only configures and installs the rest. An override of the package (`override`,
  `overrideAttrs`, patches, sources) reaches the modules build too; one that only changes `postInstall` or the defaults
  does not. ponytail: a change of QML alone still rebuilds the modules once; narrow the modules' `src` if that costs.
- `nixosModules.default` (`nix/nixos-module.nix`) registers the package as session
  and systemd package once `programs.rekta-shell.enable` is set (`plymouth.enable` works on its own, default off);
  `homeManagerModules.default` (`nix/home-module.nix`) is the per-user counterpart.
  Both build the package with the importing configuration's pkgs. The `nixos-module`
  and `home-module` checks evaluate them: with defaults a system's `toplevel` stays
  the same, enabled the session is registered and the typeface Figtree
  installed (`installFont`, default on, `false` to opt out). New options take effect only
  with `enable` (`plymouth.enable` aside): an option may default on once enabled, but importing a module without
  `enable` still changes nothing.
- The overlay (`overlays.default`) builds `rekta-shell` against the importing
  configuration's nixpkgs.
- The shell knows its version from the spec's `Version` alone: CMake takes the base for `project(VERSION)` and the
  tag-form string for `REKTA_VERSION`, which the starters use for `rekta-shell --version` and put into the
  environment; the shell logs `rekta-shell <version>` at start and offers it as the property `ShellVersion` of
  `rekta.Actions1`. A checkout run through `qs` reports `unknown`.
- The flake keeps the commit out of the build. `rekta-shell-unversioned` is the cached package, which the checks, the
  QML tests and qmllint build against and which a commit that leaves the sources alone does not change. The flake
  outputs `rekta-shell` and `default` are `nix/with-version.nix`, a thin layer over it: wrappers that set
  `REKTA_VERSION` to the base plus `+<commit>` or `+<commit>-dirty` (the build has no `.git`), and a copy of
  `rekta-shell.service` in `lib/systemd/user` whose `ExecStart` runs the wrapper, so the session reports the same
  version as the command. The modules apply the layer through the internal option `versionSuffix`, which the flake
  sets; imported without the flake they leave the package as built.
