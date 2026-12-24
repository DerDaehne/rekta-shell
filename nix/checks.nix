{ pkgs, self }:

let
  rekta-shell = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-shell-unversioned;
  # The package users get: the same build with the commit behind its version.
  versioned = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-shell;
  rekta-qmllint = pkgs.callPackage ./qmllint.nix { inherit rekta-shell; };
  # The tests import the shell's directories by relative path, so both stand side by side here.
  qml = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../shell
      ../settings
      ../lockscreen
      ../splash
      ../kwin/tabbox/rekta-recent/contents/ui
      ../tests
    ];
  };
  dist = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-design-dist;
  plymouth-themes = self.packages.${pkgs.stdenv.hostPlatform.system}.plymouth-themes;
  sounds = self.packages.${pkgs.stdenv.hostPlatform.system}.sounds;
  figtreeLight = "${self.inputs.rekta-design}/core/fonts/figtree-300.ttf";
  qt = pkgs.kdePackages;
  inherit (pkgs) lib;
  # Every KWin effect whose motion Rekta defines, as kwin/kwinrc locks it.
  lockedKwinEffects = [
    "glide"
    "scale"
    "fade"
    "squash"
    "magiclamp"
    "maximize"
    "fullscreen"
    "slide"
    "fadedesktop"
    "fadingpopups"
    "slidingpopups"
    "login"
  ];
  # The unit and drop-ins of the rekta session, relative to a user-unit directory.
  userUnits = [
    "rekta-shell.service"
    "plasma-kwin_wayland.service.d/rekta-session.conf"
    "plasma-kded6.service.d/rekta-session.conf"
    "plasma-ksplash.service.d/rekta-session.conf"
    "plasma-plasmashell.service.d/rekta-session.conf"
    "plasma-workspace.target.d/rekta-shell.conf"
  ];
  # The removed start tempo, once set, fails an assertion that says why.
  removedOptionStops =
    assertions:
    lib.any (
      a:
      !a.assertion
      && lib.hasInfix "The Start always turns at Rekta's pace for a called place; there is no setting." a.message
    ) assertions;

  # A background "picture" without a path, once enabled, fails an assertion that says what to set.
  pictureWithoutPathStops =
    assertions:
    lib.any (a: !a.assertion && lib.hasInfix "set it to the picture's path" a.message) assertions;

  # A NixOS system of the given modules, and the derivation of its toplevel, without building anything.
  system =
    modules:
    (self.inputs.nixpkgs.lib.nixosSystem {
      modules = [
        {
          nixpkgs.hostPlatform = pkgs.stdenv.hostPlatform.system;
          boot.isContainer = true;
          system.stateVersion = "26.11";
        }
      ]
      ++ modules;
    }).config;
  toplevel = modules: (system modules).system.build.toplevel.drvPath;

  # A system with the tiling option and a setting of every kind.
  tiledSystem = system [
    self.nixosModules.default
    {
      services.desktopManager.plasma6.enable = true;
      programs.rekta-shell = {
        enable = true;
        tiling = {
          enable = true;
          settings = {
            screenGapBetween = 4;
            limitTileWidth = true;
            limitTileWidthRatio = 1.5;
            screenDefaultLayout = "OUTPUT-1:columns";
            floatConfig = "a\\nb\nc";
          };
        };
      };
    }
  ];

  # The home-manager module evaluated with stand-ins for home.packages, fonts.fontconfig.enable and assertions, so the checks need no home-manager input.
  homeConfig =
    modules:
    (lib.evalModules {
      modules = [
        {
          options.fonts.fontconfig.enable = lib.mkEnableOption "fontconfig";
          options.assertions = lib.mkOption {
            type = lib.types.listOf lib.types.unspecified;
            default = [ ];
          };
          options.home.packages = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [ ];
          };
        }
        { _module.args.pkgs = pkgs; }
        self.homeManagerModules.default
      ]
      ++ modules;
    }).config;
in
{
  package = rekta-shell;

  # Quickshell loads the shell's modules into its own process; a Quickshell linking another Qt must stop the build.
  package-refuses-foreign-qt =
    let
      foreignQuickshell = rekta-shell.quickshell.overrideAttrs { buildInputs = [ ]; };
      foreign = rekta-shell.override { quickshell = foreignQuickshell; };
    in
    assert lib.assertMsg (
      !(builtins.tryEval foreign.drvPath).success
    ) "rekta-shell builds with a Quickshell that links another Qt";
    pkgs.runCommand "rekta-shell-package-refuses-foreign-qt" { } "touch $out";

  # A system or home profile links share/ and etc/xdg of its packages into every session's XDG dirs and lib/qt-6/plugins
  # into its plugin path, Plasma's too: the package may bring no KWin effects, config defaults, plugins or shell
  # packages (a lock screen) there. Its QML modules lie in the namespace RektaShell, which nothing of Plasma
  # imports, so lib/qt-6/qml may hold that alone.
  profile-leaves-plasma-alone =
    let
      profile = pkgs.buildEnv {
        name = "rekta-shell-profile";
        paths = [ rekta-shell ];
      };
    in
    pkgs.runCommand "rekta-shell-profile-leaves-plasma-alone" { } ''
      for path in share/kwin share/plasma etc/xdg lib/qt-6/plugins; do
        if [ -e ${profile}/$path ]; then
          echo "a profile with the rekta package puts $path into every session" >&2
          exit 1
        fi
      done
      other=$(ls ${profile}/lib/qt-6/qml | grep -vx RektaShell || true)
      if [ -n "$other" ]; then
        echo "a profile with the rekta package puts $other into every session's QML imports" >&2
        exit 1
      fi
      touch $out
    '';

  # The session files are templates; one that keeps a placeholder or an empty value would only fail in a session.
  session-files-are-filled = pkgs.runCommand "rekta-shell-session-files-are-filled" { } ''
    cd ${rekta-shell}
    if grep -rIE '@[A-Za-z_]+@' bin libexec share/systemd share/wayland-sessions; then
      echo "a placeholder is left in the package" >&2
      exit 1
    fi
    grep -qF 'QT_PLUGIN_PATH="${rekta-shell}/lib/rekta-kwin/plugins' libexec/rekta-kwin
    grep -qF 'XDG_DATA_DIRS="${rekta-shell}/share/rekta-kwin:' libexec/rekta-kwin
    grep -qF 'XDG_CONFIG_DIRS="${rekta-shell}/share/rekta-kwin/kwin$tiling$chosen:' libexec/rekta-kwin
    grep -qF 'XDG_CONFIG_DIRS="${rekta-shell}/share/rekta-kded:' libexec/rekta-kded
    # rekta-kwin puts this directory on the import path of the greeter, whose lock screen asks the shell through it.
    test -f lib/qt-6/qml/RektaShell/DBus/qmldir
    grep -qx '\[Module-mprisservice\]\[$i\]' share/rekta-kded/kded5rc
    # Every program of the rekta session finds the sound theme by this default; no other session reads the directory.
    grep -qF 'XDG_CONFIG_DIRS="${rekta-shell}/share/rekta-session:' libexec/rekta-session
    test "$(sed -n '/^\[Sounds\]/,$s/^Theme=//p' share/rekta-session/kdeglobals)" = rekta
    diff -r --no-dereference ${../sounds/rekta} share/sounds/rekta
    # rekta-ksplash hands ksplashqml this package by its path; it lies where only the rekta session looks.
    grep -qF '"${rekta-shell}/share/rekta-kwin/splash/rekta-splash"' libexec/rekta-ksplash
    grep -qF '"KPackageStructure": "Plasma/LookAndFeel"' share/rekta-kwin/splash/rekta-splash/metadata.json
    test -f share/rekta-kwin/splash/rekta-splash/contents/splash/Splash.qml
    # The greeter KWin starts finds the lock screen's package by this name, under KWin's data dirs alone.
    grep -qx '  export PLASMA_DEFAULT_SHELL=rekta-lockscreen' libexec/rekta-kwin
    grep -qF '"Id": "rekta-lockscreen"' share/rekta-kwin/plasma/shells/rekta-lockscreen/metadata.json
    test -f share/rekta-kwin/plasma/shells/rekta-lockscreen/contents/lockscreen/LockScreen.qml
    if grep -q PLASMA_DEFAULT_SHELL libexec/rekta-session; then
      echo "the start script hands the lock screen's package to the user manager, where the logout greeter misses it" >&2
      exit 1
    fi
    touch $out
  '';

  # The tiling option switches Krohnkite on in the session's own kwinrc with the settings given, as KConfig reads them; the
  # person's own kwinrc wins over both, and a package without the option brings no such file.
  tiling-is-an-option =
    pkgs.runCommand "rekta-shell-tiling-is-an-option" { nativeBuildInputs = [ qt.kconfig ]; }
      ''
        test ! -e ${rekta-shell}/share/rekta-kwin/kwin-tiling
        kwin=${tiledSystem.programs.rekta-shell.package.unversioned}/share/rekta-kwin
        mkdir -p home/.config
        export HOME=$PWD/home XDG_CONFIG_HOME=$PWD/home/.config
        expect() {
          got=$(XDG_CONFIG_DIRS=$kwin/kwin:$kwin/kwin-tiling kreadconfig6 --file kwinrc --group "$1" --key "$2")
          test "$got" = "$3" || { echo "[$1] $2 is '$got', not '$3'" >&2; exit 1; }
        }
        expect Plugins krohnkiteEnabled true
        expect Plugins rekta-fadebackEnabled true
        expect Script-krohnkite screenGapBetween 4
        expect Script-krohnkite limitTileWidth true
        expect Script-krohnkite screenDefaultLayout OUTPUT-1:columns
        expect Script-krohnkite floatConfig "$(printf 'a\\nb\nc')"
        case $(XDG_CONFIG_DIRS=$kwin/kwin-tiling kreadconfig6 --file kwinrc --group Script-krohnkite --key limitTileWidthRatio) in
        1.5|1.50*) ;;
        *) echo "limitTileWidthRatio is not 1.5" >&2; exit 1 ;;
        esac
        printf '[Plugins]\nkrohnkiteEnabled=false\n[Script-krohnkite]\nscreenGapBetween=0\n' > home/.config/kwinrc
        expect Plugins krohnkiteEnabled false
        expect Script-krohnkite screenGapBetween 0
        touch $out
      '';

  # The shell writes the choice of tiling where rekta-kwin has KWin look, and its shortcut reaches the service.
  tiling-wiring = pkgs.runCommand "rekta-shell-tiling-wiring" { } ''
    shell=${../shell/shell.qml}
    grep -qF 'Quickshell.env("HOME"))}/kwin/kwinrc`' $shell || { echo "shell.qml: the chosen tiling must go to kwin/kwinrc in the state directory" >&2; exit 1; }
    grep -qF '/rekta-shell/kwin"' ${../session/rekta-kwin} || { echo "rekta-kwin: KWin must read rekta-shell/kwin of the state directory" >&2; exit 1; }
    for line in "settings: settingsFiles" "screens: primary.screens" "windows: running" "file: tilingFile"; do
      grep -A7 -xF "        id: tiling" $shell | grep -qxF "        $line" || { echo "shell.qml: Tiling must have $line" >&2; exit 1; }
    done
    grep -A3 -xF '        name: "tiling"' $shell | grep -qxF "        onPressed: tiling.switchArrangement()" || { echo "shell.qml: the shortcut must switch the arrangement" >&2; exit 1; }
    touch $out
  '';

  # The file the shell writes for a choice of tiling, as KConfig reads it below the tiling option's file and a person's own
  # kwinrc that is a read-only link, as a configuration tool makes it: a chosen key wins over both, any other is only a default.
  tiling-chosen-in-rekta-wins =
    pkgs.runCommand "rekta-shell-tiling-chosen-in-rekta-wins"
      {
        nativeBuildInputs = [
          qt.kconfig
          pkgs.nodejs
        ];
      }
      ''
        kwin=${tiledSystem.programs.rekta-shell.package.unversioned}/share/rekta-kwin
        mkdir -p home/.config state
        export HOME=$PWD/home XDG_CONFIG_HOME=$PWD/home/.config
        ln -s ${pkgs.writeText "kwinrc" "[Plugins]\nkrohnkiteEnabled=true\n[Script-krohnkite]\nscreenGapLeft=5\nscreenDefaultLayout=:spiral\n"} home/.config/kwinrc
        choose() {
          { sed 1d ${../shell/Settings/TilingLayer.js}
            echo "const settings = { userValues: $1, nixValues: { tilingGap: 'wide' } };"
            echo "process.stdout.write(textOf([{ name: 'TALL', width: 1, height: 2 }], choicesOf(settings), { narrow: 3, wide: 7 }));"
          } | node - > state/kwinrc
        }
        expect() {
          got=$(XDG_CONFIG_DIRS=$kwin/kwin:$kwin/kwin-tiling:$PWD/state kreadconfig6 --file kwinrc --group "$1" --key "$2")
          test "$got" = "$3" || { echo "[$1] $2 is '$got', not '$3'" >&2; exit 1; }
        }
        choose "{}"
        expect Plugins krohnkiteEnabled true
        expect Script-krohnkite screenDefaultLayout :spiral
        expect Script-krohnkite screenGapLeft 5
        expect Script-krohnkite screenGapBetween 4
        expect Script-krohnkite screenGapRight 7
        choose "{ tiling: 'off', tilingTall: 'halves', tilingGap: 'narrow' }"
        expect Plugins krohnkiteEnabled false
        expect Script-krohnkite screenDefaultLayout TALL:binarytree,:tile
        expect Script-krohnkite screenGapLeft 3
        expect Script-krohnkite screenGapBetween 3
        touch $out
      '';

  # NixOS collects user units from systemd.packages only under etc/systemd/user and lib/systemd/user, so the package
  # installs them there (the nixos-module check proves they reach an enabled system's /etc/systemd/user).
  user-units-are-where-nixos-looks =
    pkgs.runCommand "rekta-shell-user-units-are-where-nixos-looks" { }
      ''
        for unit in ${lib.escapeShellArgs userUnits}; do
          test -f ${rekta-shell}/lib/systemd/user/$unit || { echo "lib/systemd/user has no $unit" >&2; exit 1; }
        done
        touch $out
      '';

  # The KWin effects whose motion Rekta defines stay off in the rekta session, whatever the person's own kwinrc says;
  # a person's value for anything else (here the blur strength) still counts.
  kwin-effects-rekta-replaces =
    pkgs.runCommand "rekta-shell-kwin-effects-rekta-replaces"
      {
        nativeBuildInputs = [ qt.kconfig ];
      }
      ''
            session=${rekta-shell}/share/rekta-kwin/kwin
            effects="${lib.concatStringsSep " " lockedKwinEffects}"
            locked=$(grep -c '^[a-z-]*Enabled\[\$i\]=false$' $session/kwinrc)
            test "$locked" -eq ${toString (builtins.length lockedKwinEffects)} || { echo "kwinrc locks $locked effects, the check lists ${toString (builtins.length lockedKwinEffects)}" >&2; exit 1; }
            mkdir -p home/.config
            { echo '[Plugins]'; for e in $effects; do echo "''${e}Enabled=true"; done; echo dialogparentEnabled=false;
              echo '[Effect-blur]'; echo 'BlurStrength=3'; } > home/.config/kwinrc
            export HOME=$PWD/home XDG_CONFIG_HOME=$PWD/home/.config
            for e in $effects; do
              grep -qx "''${e}Enabled\[\$i\]=false" $session/kwinrc || { echo "$e is not locked off" >&2; exit 1; }
              test "$(XDG_CONFIG_DIRS=$session kreadconfig6 --file kwinrc --group Plugins --key ''${e}Enabled)" = false \
                || { echo "the person's own kwinrc turns $e on in the rekta session" >&2; exit 1; }
              test "$(XDG_CONFIG_DIRS=/nonexistent kreadconfig6 --file kwinrc --group Plugins --key ''${e}Enabled)" = true \
                || { echo "without the session's file $e is not the person's own" >&2; exit 1; }
            done
            test "$(XDG_CONFIG_DIRS=$session kreadconfig6 --file kwinrc --group Plugins --key dialogparentEnabled)" = false \
          || { echo "the session locks a plugin switch that is the person's own" >&2; exit 1; }
        test "$(XDG_CONFIG_DIRS=$session kreadconfig6 --file kwinrc --group Effect-blur --key BlurStrength)" = 3 \
              || { echo "a locked key keeps the person's blur strength from counting" >&2; exit 1; }
            touch $out
      '';

  # KWin's window switcher is Rekta's recent stack in the rekta session alone: the layout lies where only that session's
  # KWin looks, and its kwinrc locks the layout and the switcher's look over the person's own; without the session's file
  # the person's choice counts.
  kwin-window-switcher-is-rekta-only =
    pkgs.runCommand "rekta-shell-kwin-window-switcher-is-rekta-only"
      {
        nativeBuildInputs = [
          qt.kconfig
          pkgs.jq
        ];
      }
      ''
        session=${rekta-shell}/share/rekta-kwin/kwin
        layout=$session/tabbox/rekta-recent
        test "$(jq -r .KPackageStructure $layout/metadata.json)" = KWin/WindowSwitcher
        test "$(jq -r .KPlugin.Id $layout/metadata.json)" = rekta-recent
        test -f $layout/contents/ui/main.qml
        test -f $layout/contents/ui/ShellLook.qml
        stray=$(find ${rekta-shell} -name rekta-recent -not -path "$session/*")
        test -z "$stray" || { echo "the layout also lies at $stray, where another session may find it" >&2; exit 1; }
        mkdir -p home/.config
        printf '[TabBox]\nLayoutName=thumbnail_grid\nShowTabBox=false\nHighlightWindows=true\nDelayTime=40\n' > home/.config/kwinrc
        export HOME=$PWD/home XDG_CONFIG_HOME=$PWD/home/.config
        read_key() { XDG_CONFIG_DIRS=$1 kreadconfig6 --file kwinrc --group TabBox --key "$2"; }
        expect() {
          test "$(read_key "$1" "$2")" = "$3" || { echo "TabBox $2 reads '$(read_key "$1" "$2")' with XDG_CONFIG_DIRS=$1, not $3" >&2; exit 1; }
        }
        expect $session LayoutName rekta-recent
        expect $session ShowTabBox true
        expect $session HighlightWindows false
        expect $session DelayTime 40
        expect /nonexistent LayoutName thumbnail_grid
        expect /nonexistent HighlightWindows true
        touch $out
      '';

  # The settings app is found by its desktop entry in every session, so the entry and the wrapper must be there, and the
  # entry must not hide itself from Plasma.
  settings-app =
    pkgs.runCommand "rekta-shell-settings-app" { nativeBuildInputs = [ pkgs.desktop-file-utils ]; }
      ''
        desktop=${rekta-shell}/share/applications/rekta-settings.desktop
        desktop-file-validate $desktop
        grep -qx "Exec=rekta-settings" $desktop
        if grep -qE "^(OnlyShowIn|NotShowIn|NoDisplay|Hidden)=" $desktop; then
          echo "the settings entry hides itself in some session" >&2
          exit 1
        fi
        test -x ${rekta-shell}/bin/rekta-settings
        grep -qF "${rekta-shell.quickshell}/bin" ${rekta-shell}/bin/.rekta-settings-wrapped
        grep -qF "${rekta-shell}/share/rekta-settings" ${rekta-shell}/bin/.rekta-settings-wrapped
        grep -qx "//@ pragma AppId rekta-settings" ${rekta-shell}/share/rekta-settings/shell.qml
        grep -q "no-duplicate" ${rekta-shell}/bin/.rekta-settings-wrapped
        grep -qF 'export REKTA_SHELL_LAUNCH="''${REKTA_SHELL_LAUNCH:-systemd}"' ${rekta-shell}/bin/.rekta-settings-wrapped
        grep -q "^export MALLOC_CONF=.*background_thread:true" ${rekta-shell}/bin/.rekta-settings-wrapped
        touch $out
      '';

  # Quickshell keeps every debug line of its own in a log in the runtime directory, in memory and without bound, unless
  # it is told not to: every starter that runs a configuration tells it (an `ipc` call runs none).
  starters-skip-detailed-logs =
    let
      nested = pkgs.callPackage ./nested.nix {
        inherit rekta-shell;
        inherit (self.packages.${pkgs.stdenv.hostPlatform.system}) rekta-backgrounds;
      };
    in
    pkgs.runCommand "rekta-shell-starters-skip-detailed-logs" { } ''
      for starter in ${rekta-shell}/bin/.rekta-shell-wrapped ${rekta-shell}/bin/.rekta-settings-wrapped ${lib.getExe nested}; do
        grep -e '--path' "$starter" | grep -v ' ipc ' >runs || { echo "$starter starts no configuration" >&2; exit 1; }
        if grep -v -e '--no-detailed-logs' runs; then
          echo "$starter starts Quickshell with its detailed log" >&2
          exit 1
        fi
      done
      touch $out
    '';

  # Without it a program moves every screen at the rate the primary one had at its start.
  windows-move-at-their-screens-rate =
    pkgs.runCommand "rekta-shell-windows-move-at-their-screens-rate" { }
      ''
        for config in rekta-shell rekta-settings; do
          grep -qxF "    PaceByFrames {}" ${rekta-shell}/share/$config/shell.qml || { echo "$config lacks PaceByFrames"; exit 1; }
        done
        touch $out
      '';

  # The rules a screen's beat keeps for several windows, which offscreen tests cannot tell apart: there all windows draw at once.
  pace-beat = pkgs.runCommandCC "rekta-shell-pace-beat" { } ''
    $CXX -std=c++20 -Wall -Wextra -Werror -I ${../plugins/pace} ${../tests/pace_beat_test.cpp} -o test
    ./test > $out || { cat $out >&2; exit 1; }
  '';

  # A probe with the pragmas of the shell's and the settings app's own files, run by the real Quickshell: the setting stands
  # in the process that collects, and not in what it starts, so no other app gets it.
  collects-garbage-in-one-go =
    pkgs.runCommand "rekta-shell-collects-garbage-in-one-go"
      { nativeBuildInputs = [ rekta-shell.quickshell ]; }
      ''
        export HOME=$PWD XDG_RUNTIME_DIR=$PWD/run QT_QPA_PLATFORM=offscreen
        mkdir -m 700 run
        for config in rekta-shell rekta-settings; do
          mkdir $config
          sed '/^import/,$d' ${rekta-shell}/share/$config/shell.qml > $config/shell.qml
          cat >> $config/shell.qml <<'QML'
        import QtQuick
        import Quickshell
        import Quickshell.Io

        ShellRoot {
            Process {
                command: ["sh", "-c", "echo started=''${QV4_GC_TIMELIMIT-unset}"]
                running: true
                stdout: StdioCollector {
                    onStreamFinished: {
                        console.log(`own=''${Quickshell.env("QV4_GC_TIMELIMIT")} ''${text.trim()}.`);
                        Qt.quit();
                    }
                }
            }
        }
        QML
          timeout 60 quickshell --path $PWD/$config > $config.log 2>&1 || true
          grep -F 'own=0 started=unset.' $config.log || { cat $config.log; exit 1; }
        done
        touch $out
      '';

  # The rekta drop-in replaces KWin's command in both sessions, so a Plasma update that changes the command must fail here.
  kwin-drop-in-follows-plasma = pkgs.runCommand "rekta-shell-kwin-drop-in-follows-plasma" { } ''
    plasma=$(sed -n 's/^ExecStart=//p' ${qt.kwin}/share/systemd/user/plasma-kwin_wayland.service)
    rekta=$(sed -n 's|^ExecStart=${rekta-shell}/libexec/rekta-kwin ||p' \
      ${rekta-shell}/share/systemd/user/plasma-kwin_wayland.service.d/rekta-session.conf)
    if [ "$rekta" != "$plasma" ]; then
      echo "the rekta drop-in runs '$rekta' through rekta-kwin, plasma-kwin_wayland.service runs '$plasma'" >&2
      exit 1
    fi
    touch $out
  '';

  # The same for kded6: its drop-in replaces kded6's command in both sessions.
  kded-drop-in-follows-plasma = pkgs.runCommand "rekta-shell-kded-drop-in-follows-plasma" { } ''
    plasma=$(sed -n 's/^ExecStart=//p' ${qt.kded}/share/systemd/user/plasma-kded6.service)
    rekta=$(sed -n 's|^ExecStart=${rekta-shell}/libexec/rekta-kded ||p' \
      ${rekta-shell}/share/systemd/user/plasma-kded6.service.d/rekta-session.conf)
    if [ "$rekta" != "$plasma" ]; then
      echo "the rekta drop-in runs '$rekta' through rekta-kded, plasma-kded6.service runs '$plasma'" >&2
      exit 1
    fi
    touch $out
  '';

  # The same for KSplash: its drop-in replaces ksplashqml's command in both sessions.
  ksplash-drop-in-follows-plasma = pkgs.runCommand "rekta-shell-ksplash-drop-in-follows-plasma" { } ''
    plasma=$(sed -n 's/^ExecStart=//p' ${qt.plasma-workspace}/share/systemd/user/plasma-ksplash.service)
    rekta=$(sed -n 's|^ExecStart=${rekta-shell}/libexec/rekta-ksplash ||p' \
      ${rekta-shell}/share/systemd/user/plasma-ksplash.service.d/rekta-session.conf)
    if [ "$rekta" != "$plasma" ]; then
      echo "the rekta drop-in runs '$rekta' through rekta-ksplash, plasma-ksplash.service runs '$plasma'" >&2
      exit 1
    fi
    touch $out
  '';

  # The spellings of "dock" that tell the fade-back the shell's surfaces apart (the Start's "dOck", the session bar's
  # "DOCK", the key map's "Dock" and others) are docks only while KWin ignores the case as it types a layer surface; else
  # KWin takes them for normal windows.
  kwin-types-docks-ignoring-case = pkgs.runCommand "rekta-shell-kwin-types-docks-ignoring-case" { } ''
    # Read to a file: `grep -q` ending a pipeline early would hand tar a SIGPIPE, which pipefail reports as a miss.
    tar -xOf ${qt.kwin.src} --wildcards '*/src/layershellv1window.cpp' > layershellv1window.cpp
    if ! grep -qF 'scopeToType.value(scope.toLower(),' layershellv1window.cpp; then
      echo "KWin no longer types a layer surface by its lowercased namespace; the shell's spellings of \"dock\" need other tags" >&2
      exit 1
    fi
    touch $out
  '';

  # rekta-metahold hands the keys it held on as KWin's forwarding filter and key processing do, and the shell frees them
  # through the method the effect exports. Each line KWin runs for a key is asked of the effect's flush too.
  metahold-hands-keys-on-as-kwin-does =
    pkgs.runCommand "rekta-shell-metahold-hands-keys-on-as-kwin-does" { }
      ''
        # Read to files: `grep -q` ending a pipeline early would hand tar a SIGPIPE, which pipefail reports as a miss.
        tar -xOf ${qt.kwin.src} --wildcards '*/src/input.cpp' > input.cpp
        tar -xOf ${qt.kwin.src} --wildcards '*/src/keyboard_input.cpp' > keyboard_input.cpp
        tar -xOf ${qt.kwin.src} --wildcards '*/src/wayland/seat.h' > seat.h
        sed -n '/^class ForwardInputFilter/,/^};/p' input.cpp > forward.cpp
        sed -n '/^void KeyboardInputRedirection::processKey/,/^}/p' keyboard_input.cpp > process.cpp
        effect=${../kwin/metahold/metahold.cpp}
        expect() {
          grep -qF "$2" "$1" || {
            echo "KWin ($1) no longer has '$2'; rekta-metahold's KeyHold::flush copies it as '$3'" >&2
            exit 1
          }
          grep -qF "$3" "$effect" || {
            echo "rekta-metahold's KeyHold::flush no longer has '$3', which copies '$2' of KWin ($1)" >&2
            exit 1
          }
        }
        expect forward.cpp 'input()->keyboard()->update();' 'input()->keyboard()->update();'
        expect forward.cpp 'seat->setTimestamp(event->timestamp);' 'seat->setTimestamp(held.event.timestamp);'
        expect forward.cpp 'seat->notifyKeyboardKey(event->nativeScanCode, event->state, event->serial);' 'seat->notifyKeyboardKey(held.event.nativeScanCode, held.event.state, held.event.serial);'
        expect process.cpp 'm_xkb->forwardModifiers();' 'input()->keyboard()->xkb()->forwardModifiers();'
        grep -qF 'void focusedKeyboardSurfaceAboutToChange(SurfaceInterface *nextSurface);' seat.h || {
          echo "KWin's seat no longer says focusedKeyboardSurfaceAboutToChange; rekta-metahold waits for it" >&2
          exit 1
        }
        grep -qF 'Q_SCRIPTABLE void releaseKeys()' "$effect" || {
          echo "rekta-metahold no longer exports releaseKeys, which the Start's Meta shortcut calls" >&2
          exit 1
        }
        grep -qF '"org.kde.rekta.MetaHold", "releaseKeys"' ${../shell/services/MetaHoldEffect.qml} || {
          echo "the shell no longer calls rekta-metahold's releaseKeys" >&2
          exit 1
        }
        touch $out
      '';

  # rekta-reflow takes a window's last picture and its new place as KWin announces a change of its frame: KWin must have
  # set what it asks for by then, and not yet have changed the frame, neither of a Wayland window nor of an X11 one. What
  # it asks for becomes the window's own frame only once the program has answered every size, and before the frame changes.
  reflow-hears-of-a-new-place-before-the-frame-changes =
    pkgs.runCommand "rekta-shell-reflow-hears-of-a-new-place-before-the-frame-changes" { }
      ''
        for file in window xdgshellwindow x11window; do
          tar -xOf ${qt.kwin.src} --wildcards "*/src/$file.cpp" > $file.cpp
        done
        # in <file> <function> <first> <second>: the function's first two lines that hold either are these, in this order.
        in_order() {
          sed -n "/^void $2(/,/^}/p" "$1" | grep -oF -e "$3" -e "$4" | head -2 | diff <(printf '%s\n' "$3" "$4") - >&2 || {
            echo "KWin's $2 ($1) no longer has '$3' before '$4'; rekta-reflow counts on it" >&2
            exit 1
          }
        }
        in_order window.cpp Window::moveResize 'setMoveResizeGeometry(rect);' 'moveResizeInternal(rect, MoveResizeMode::MoveResize);'
        in_order window.cpp Window::move 'setMoveResizeGeometry(' 'moveResizeInternal('
        in_order xdgshellwindow.cpp XdgSurfaceWindow::moveResizeInternal 'Q_EMIT frameGeometryAboutToChange();' 'const QSizeF requestedFrameSize'
        in_order xdgshellwindow.cpp XdgToplevelWindow::handleRoleCommit '!m_configureTimer->isActive() && m_configureEvents.isEmpty()' 'setMoveResizeGeometry(frameGeometry);'
        in_order xdgshellwindow.cpp XdgToplevelWindow::handleRoleCommit 'setMoveResizeGeometry(frameGeometry);' ' updateGeometry(frameGeometry);'
        in_order x11window.cpp X11Window::moveResizeInternal 'Q_EMIT frameGeometryAboutToChange();' 'm_frameGeometry = '
        for signal in frameGeometryAboutToChange frameGeometryChanged; do
          grep -qF "&Window::$signal," ${../kwin/reflow/reflow.cpp} || {
            echo "rekta-reflow no longer listens to $signal; drop or change this check with it" >&2
            exit 1
          }
        done
        touch $out
      '';

  # The two effects that share a gliding window name the same role: rekta-reflow says where its box is, rekta-fadeback
  # blurs there and nowhere else (no test holds the picture: it takes a KWin).
  gliding-window-keeps-its-blur = pkgs.runCommand "rekta-shell-gliding-window-keeps-its-blur" { } ''
    has() { grep -qF "$2" "$1" || { echo "$(basename "$1"): must have '$2'" >&2; exit 1; }; }
    has ${../kwin/reflow/reflow.cpp} 'w->setData(GlidingBoxRole, QRectF(shownBox(w, glide)));'
    has ${../kwin/reflow/reflow.cpp} 'w->setData(GlidingBoxRole, QVariant());'
    has ${../kwin/fadeback/seethrough.cpp} 'const RectF box = w->data(GlidingBoxRole).toRectF();'
    has ${../kwin/fadeback/fadeback.cpp} '&& !SeeThrough::glides(w);'
    touch $out
  '';

  # Both drop-ins run Plasma's commands through their scripts in Plasma too, so only in the rekta session may a script
  # change what the command gets. A child stands in for the command: it sees the same, run through a script with one
  # environment, as run directly with the environment the script must hand on.
  drop-ins-change-only-rekta =
    let
      tiled = tiledSystem.programs.rekta-shell.package.unversioned;
      child = pkgs.writeShellScript "child" ''
        printf 'argument %s\n' "$@"
        # Each shell counts it up, so it tells only how many shells ran before.
        unset SHLVL
        ${pkgs.coreutils}/bin/env | ${pkgs.coreutils}/bin/sort
      '';
    in
    pkgs.runCommand "rekta-shell-drop-ins-change-only-rekta" { } ''
      expect() {
        local script=$1 given=$2 handed=$3
        shift 3
        # What the script appends to the command, which the command gets as arguments of its own.
        if ! diff <(env -i $handed ${child} 'two words' --flag "$@") \
          <(env -i $given ${rekta-shell}/libexec/$script ${child} 'two words' --flag) >&2; then
          echo "$script turns '$given' into more or less than '$handed'" >&2
          exit 1
        fi
      }
      session="XDG_CONFIG_DIRS=/session/xdg XDG_DATA_DIRS=/session/share QT_PLUGIN_PATH=/session/plugins QML_IMPORT_PATH=/session/qml"
      for script in rekta-kwin rekta-kded rekta-ksplash; do
        for desktop in XDG_SESSION_DESKTOP=KDE XDG_SESSION_DESKTOP= ""; do
          expect $script "$desktop $session" "$desktop $session"
          expect $script "$desktop" "$desktop"
        done
      done

      # env keeps the last value given for a name, so an expectation names only what the script changes.
      rekta=XDG_SESSION_DESKTOP=rekta
      kded=${rekta-shell}/share/rekta-kded
      expect rekta-kded "$rekta $session" "$rekta $session XDG_CONFIG_DIRS=$kded:/session/xdg"
      expect rekta-kded "$rekta" "$rekta XDG_CONFIG_DIRS=$kded:/etc/xdg"
      splash=${rekta-shell}/share/rekta-kwin/splash/rekta-splash
      kwin=${rekta-shell}/share/rekta-kwin
      plugins=${rekta-shell}/lib/rekta-kwin/plugins
      module=${rekta-shell}/share/rekta-shell:${rekta-shell}/lib/qt-6/qml
      style="QT_QUICK_CONTROLS_STYLE=org.kde.desktop PLASMA_DEFAULT_SHELL=rekta-lockscreen"
      # The directory the shell writes the choice of tiling into comes last of the session's own, whether it is there or not.
      expect rekta-kwin "$rekta $session HOME=/user" "$rekta $session HOME=/user XDG_CONFIG_DIRS=$kwin/kwin:/user/.local/state/rekta-shell/kwin:/session/xdg \
        XDG_DATA_DIRS=$kwin:/session/share QT_PLUGIN_PATH=$plugins:/session/plugins QML_IMPORT_PATH=$module:/session/qml $style"
      state="XDG_STATE_HOME=/state HOME=/user"
      expect rekta-kwin "$rekta $state" "$rekta $state XDG_CONFIG_DIRS=$kwin/kwin:/state/rekta-shell/kwin:/etc/xdg XDG_DATA_DIRS=$kwin:/usr/local/share:/usr/share \
        QT_PLUGIN_PATH=$plugins QML_IMPORT_PATH=$module $style"

      # The tiling option adds its directory behind the session's own kwinrc, and only in the rekta session.
      tiled=${tiled}/share/rekta-kwin
      expect_tiled() { diff <(env -i $2 ${child}) <(env -i $1 ${tiled}/libexec/rekta-kwin ${child}) >&2 || { echo "with tiling, rekta-kwin turns '$1' into more or less than '$2'" >&2; exit 1; }; }
      expect_tiled "$rekta $session $state" "$rekta $session $state XDG_CONFIG_DIRS=$tiled/kwin:$tiled/kwin-tiling:/state/rekta-shell/kwin:/session/xdg \
        XDG_DATA_DIRS=$tiled:/session/share QT_PLUGIN_PATH=${tiled}/lib/rekta-kwin/plugins:/session/plugins \
        QML_IMPORT_PATH=${tiled}/share/rekta-shell:${tiled}/lib/qt-6/qml:/session/qml $style"
      expect_tiled "XDG_SESSION_DESKTOP=KDE $session" "XDG_SESSION_DESKTOP=KDE $session"
      ksplash="QML_IMPORT_PATH=$module QML_XHR_ALLOW_FILE_READ=1"
      expect rekta-ksplash "$rekta XDG_CONFIG_HOME=/cfg" "$rekta XDG_CONFIG_HOME=/cfg $ksplash" \
        $splash "" /cfg/rekta-shell/settings.json /cfg/kdeglobals
      expect rekta-ksplash "$rekta HOME=/user QML_IMPORT_PATH=/session/qml" \
        "$rekta HOME=/user QML_IMPORT_PATH=$module:/session/qml QML_XHR_ALLOW_FILE_READ=1" \
        $splash "" /user/.config/rekta-shell/settings.json /user/.config/kdeglobals
      touch $out
    '';

  # KWin makes a layer surface of a namespace it does not know, or of none, a normal window: tiling scripts place it as
  # they place an app's, out of any zone it keeps clear for itself, and glide, fade and scale animate it. Of the types
  # KWin knows, only a dock is left alone by its own effects, so every surface of the shell is one.
  shell-surfaces-are-docks = pkgs.runCommand "rekta-shell-shell-surfaces-are-docks" { } ''
    if grep -rnE --include='*.qml' 'WlrLayershell.namespace:' ${../shell} | grep -viE 'WlrLayershell.namespace: "dock"$' >&2; then
      echo "a surface of the shell is no dock to KWin" >&2
      exit 1
    fi
    # One namespace per surface in each file: a second surface in a file that names one would go without.
    if ! find ${../shell} -name '*.qml' -exec awk '
      { surfaces[FILENAME] += gsub(/PanelWindow[[:space:]]*\{/, "&") }
      /WlrLayershell\.namespace:/ { names[FILENAME]++ }
      END {
        for (file in surfaces)
          if (surfaces[file] != names[file]) {
            print file " has " surfaces[file] " surfaces but " names[file] + 0 " namespaces"
            failed = 1
          }
        exit failed
      }' {} + >&2; then
      echo "a surface of the shell names no namespace, so it is no dock to KWin" >&2
      exit 1
    fi
    touch $out
  '';

  # No unit test can load a surface: each blur goes through BlurRegion, which takes it away under less transparency.
  blur-goes-through-blur-region = pkgs.runCommand "rekta-shell-blur-goes-through-blur-region" { } ''
    if grep -rn --include='*.qml' blurRegion ${../shell} ${../settings} ${../lockscreen} ${../splash} |
      grep -v 'BackgroundEffect.blurRegion: BlurRegion {$'; then
      echo "a surface blurs past BlurRegion, so less transparency would keep its blur" >&2
      exit 1
    fi
    touch $out
  '';

  # Rekta keeps its deprecated aliases in the generated tokens for one release only: the radii of 4, 8 and 12px, the row
  # height, surface-2, the soft status roles and three durations, whose successors last another time. Two files still
  # move at those old durations; no other file may. A rectangle is square except a tile (2px) and the round parts built on
  # its radius, so any other radius is a rectangle Rekta does not draw.
  rekta-aliases-unread = pkgs.runCommand "rekta-shell-rekta-aliases-unread" { } ''
    if grep -rnE --include='*.qml' --include='*.js' --exclude=Tokens.qml '\bradius[SML]\b|\bbeads(Track|Spacing|Fade)\b|\bdurationBeads\b|\bturnstileAngle\b|\bflipAngle\b|\bfontWeightBold\b|\browHeight\b|\bsurface2\b|\b[a-z][A-Za-z]*Soft\b' ${../shell} ${../settings} ${../lockscreen} ${../splash} ${../kwin}; then
      echo "the shell reads a deprecated Rekta alias (radiusS, radiusM, radiusL, a value of the beads, turnstileAngle, flipAngle, fontWeightBold, rowHeight, surface2 or a soft status role)" >&2
      exit 1
    fi
    readers=$(grep -rlE --include='*.qml' --include='*.js' --exclude=Tokens.qml '\bduration(Float|PivotGlide|PivotSize)\b' ${../shell} ${../settings} ${../lockscreen} ${../splash} ${../kwin} |
      sed -E 's|^/nix/store/[^/]+/||' | LC_ALL=C sort | tr '\n' ' ')
    if [ "$readers" != "Rekta/Panorama.qml Rekta/Pivot.qml " ]; then
      echo "the files that read a deprecated Rekta duration (durationFloat, durationPivotGlide or durationPivotSize) are not the ones listed here: $readers" >&2
      echo "a new one takes durationShort or durationModerate; one that has moved on leaves the list" >&2
      exit 1
    fi
    if grep -rnE --include='*.qml' --exclude=Tokens.qml '\b(radius|(top|bottom)(Left|Right)Radius): ' ${../shell} ${../settings} ${../lockscreen} ${../splash} |
      grep -vE '(radius|Radius): (Tokens\.radiusTile|2 \* Tokens\.radiusTile|parent\.radius|0)$'; then
      echo "a rectangle has a corner radius other than a tile's" >&2
      exit 1
    fi
    touch $out
  '';

  # Qt's font.features replaces the whole set, so a list without ss02 takes Rekta's disambiguation set (typography.md:307–319)
  # from its text: every list names ss02 or comes from Typeface, and a text that sets a family sets its list beside it.
  typeface-sets-ss02 = pkgs.runCommand "rekta-shell-typeface-sets-ss02" { } ''
    files=$(find ${../shell} ${../settings} ${../lockscreen} ${../splash} ${../kwin/tabbox/rekta-recent/contents/ui} ${../tests} -name '*.qml')
    # tst_typeface sets the lists it compares with and without ss02 on purpose.
    if grep -nE --exclude=tst_typeface.qml 'font\.features[[:space:]]*:' $files | grep -vE 'Typeface\.(features|tabular)|ss02'; then
      echo "a font.features list without ss02 replaces Rekta's whole set: take Typeface.features or Typeface.tabular" >&2
      exit 1
    fi
    for file in $files; do
      awk '
        { line[NR] = $0 }
        END {
          for (i = 1; i <= NR; i++) {
            if (line[i] !~ /font\.family[[:space:]]*:/) continue
            match(line[i], /^[[:space:]]*/)
            indent = substr(line[i], 1, RLENGTH)
            found = 0
            for (j = i - 8; j <= i + 8; j++)
              if (j >= 1 && j <= NR && index(line[j], indent "font.features") == 1) found = 1
            if (!found) { printf "%s:%d: font.family without a font.features beside it\n", FILENAME, i; bad = 1 }
          }
          exit bad
        }' "$file" || {
        echo "a text sets a family without Typeface.features: it would lose ss02" >&2
        exit 1
      }
    done
    touch $out
  '';

  # Touching Quickshell's DesktopEntries starts its watcher on every parent directory up to /, which reads all entries
  # again on any file there; the shell reads them through AppEntries alone. The session bar's and the Start's windows no
  # unit test can instantiate: their system monitor and pins follow the entries only as written here.
  apps-come-from-app-entries = pkgs.runCommand "rekta-shell-apps-come-from-app-entries" { } ''
    if grep -rnE --include='*.qml' --include='*.js' '\bDesktopEntries\b|heuristicLookup' ${../shell} ${../settings} ${../lockscreen} ${../splash}; then
      echo "the shell reads desktop entries through Quickshell's DesktopEntries instead of AppEntries" >&2
      exit 1
    fi
    grep -qF 'systemMonitor: AppEntries.ready ? AppEntries.byId("org.kde.plasma-systemmonitor") : null' ${../shell/SessionSurface.qml} || {
      echo "SessionSurface.qml: the system monitor must be looked up through AppEntries.ready, or it never follows the entries" >&2
      exit 1
    }
    grep -qF 'pinned: Rules.pinnedApps(installed.list, surface.listedPins)' ${../shell/StartSurface.qml} || {
      echo "StartSurface.qml: the pins must come from the Start's own app list, or they start apps the Start does not list" >&2
      exit 1
    }
    touch $out
  '';

  # A hairline parts a menu's groups and is the app bar's edge where glass is the ground; space parts the rows of a list,
  # space and type everything else (Rekta's layout.md, "Lines only where they structure data"). Every use of `Hairline`
  # is listed here with its count, so a line between rows, at a title, a banner or a pivot goes red and a new place is a
  # decision.
  # It counts only a `Hairline {` that starts a line: a `Hairline{` without the space or a 1 px `Rectangle` passes it.
  hairlines-only-where-data-is-parted =
    pkgs.runCommand "rekta-shell-hairlines-only-where-data-is-parted" { }
      ''
        expected="Rekta/AppBar.qml 1
        Rekta/MenuSeparator.qml 1"
        found=$(cd ${../shell} && grep -rcE --include='*.qml' '^\s*Hairline \{' . | grep -v ':0$' | sed 's|^\./||; s|:| |' | sort)
        if [ "$found" != "$(printf '%s\n' "$expected" | sort)" ]; then
          echo "Hairline is used where Rekta has no line. Found:" >&2
          printf '%s\n' "$found" >&2
          exit 1
        fi
        touch $out
      '';

  # The ground's window no unit test can instantiate: it maps once its picture stands and stays mapped, and its backdrop
  # takes the screen's ratio until the window exists. Otherwise a fractional scale unmaps and maps it without end, or the
  # map reads the picture again inside the change of its own status (a binding loop). It decides only once the shell has
  # started, or it sees no own picture yet and maps with bg before it.
  ground-maps-once = pkgs.runCommand "rekta-shell-ground-maps-once" { } ''
    grep -qF 'restoreMode: Binding.RestoreNone' ${../shell/Ground.qml} || {
      echo "Ground.qml: the window must stay mapped once its picture stands" >&2
      exit 1
    }
    grep -qF 'when: panel.started && (backdrop.settled || panel.waitedOut)' ${../shell/Ground.qml} || {
      echo "Ground.qml: the window must map once the shell has started and its picture stands or the wait for it ran out" >&2
      exit 1
    }
    grep -qF 'running: panel.started && !panel.visible' ${../shell/Ground.qml} || {
      echo "Ground.qml: the wait for a picture must run from the shell's start until the window maps" >&2
      exit 1
    }
    grep -qF 'interval: panel.readWait' ${../shell/Ground.qml} || {
      echo "Ground.qml: the wait for a picture must last readWait" >&2
      exit 1
    }
    grep -qF 'onTriggered: panel.waitedOut = true' ${../shell/Ground.qml} || {
      echo "Ground.qml: a picture that never stands must not hold the window back for ever" >&2
      exit 1
    }
    grep -qF 'Component.onCompleted: Qt.callLater(() => started = true)' ${../shell/Ground.qml} || {
      echo "Ground.qml: the shell must say it has started, or the window never maps" >&2
      exit 1
    }
    grep -qF 'pictureTurned: panel.picture === panel.own && panel.own.turned' ${../shell/Ground.qml} || {
      echo "Ground.qml: the own picture's turn must reach the backdrop, or a photo taken upright is read too small" >&2
      exit 1
    }
    grep -qF 'devicePixelRatio: panel.visible ? panel.devicePixelRatio : panel.modelData?.devicePixelRatio ?? 1' ${../shell/Ground.qml} || {
      echo "Ground.qml: the backdrop must take the screen's ratio until the window exists" >&2
      exit 1
    }
    touch $out
  '';

  # Rekta's advice on a ground is measured in the settings app alone, when a picture is chosen; the shell never measures.
  shell-never-measures-the-ground =
    pkgs.runCommand "rekta-shell-shell-never-measures-the-ground" { }
      ''
        if grep -rln --include='*.qml' 'GroundCheck' ${../shell} | grep -v '/SettingsApp/SettingsView\.qml$'; then
          echo "only the settings app measures a ground (GroundCheck)" >&2
          exit 1
        fi
        touch $out
      '';

  # The lock screen stays dark whatever the ground is: its process never reads the settings, so nothing there may.
  lockscreen-ignores-the-ground = pkgs.runCommand "rekta-shell-lockscreen-ignores-the-ground" { } ''
    if grep -rnE --include='*.qml' 'Prefs\.ground|Tokens\.ground|property: "ground"|SettingsFiles' ${../lockscreen}; then
      echo "the lock screen reads the ground, which it must ignore" >&2
      exit 1
    fi
    touch $out
  '';

  # The black ground takes the blur from glass only; the surfaces that blur behind a shading must say so.
  shading-surfaces-keep-their-blur =
    pkgs.runCommand "rekta-shell-shading-surfaces-keep-their-blur" { }
      ''
        for surface in KeyMapSurface SessionSurface; do
          grep -qF 'shading: true' ${../shell}/$surface.qml || {
            echo "$surface blurs behind a shading but does not say so, so the black ground would take its blur" >&2
            exit 1
          }
        done
        for surface in Bar StartSurface ReadoutSurface; do
          if grep -qF 'shading: true' ${../shell}/$surface.qml; then
            echo "$surface blurs behind glass but says shading, so the black ground would keep its blur" >&2
            exit 1
          fi
        done
        touch $out
      '';

  rekta-backgrounds =
    let
      backgrounds = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-backgrounds;
      sky = "${backgrounds}/share/wallpapers/rekta-sky";
    in
    pkgs.runCommand "rekta-shell-rekta-backgrounds"
      {
        nativeBuildInputs = [
          pkgs.jq
        ];
      }
      ''
        jq -e '.KPlugin.Id == "rekta-sky" and .KPlugin.License == "CC0-1.0" and (.KPlugin.Authors[0].Name | contains("Claude"))' ${sky}/metadata.json
        # RIFF header, then the lossless bitstream: its 14-bit width and height minus one follow the signature byte.
        image=${sky}/contents/images/1920x1080.webp
        test "$(head -c 16 $image | tail -c 4)" = "VP8L"
        size=$(od -An -tu4 -j21 -N4 $image)
        test $(( (size & 16383) + 1 )) = 1920
        test $(( ((size >> 14) & 16383) + 1 )) = 1080
        grep -F "CC0" ${backgrounds}/share/licenses/rekta-backgrounds/LICENSE
        # The shell's own package holds none of it, so its cache is unaffected by the images.
        test ! -e ${rekta-shell}/share/wallpapers
        # Its programs read the WebP through Qt's plugin of qtimageformats, which Quickshell does not bring.
        test -e ${qt.qtimageformats}/lib/qt-6/plugins/imageformats/libqwebp.so
        for program in rekta-shell rekta-settings; do
          grep -qF "QT_PLUGIN_PATH='${qt.qtimageformats}/lib/qt-6/plugins'" ${rekta-shell}/bin/$program || {
            echo "$program leaves Qt's WebP plugin off its plugin path, so the ground sky cannot be read" >&2
            exit 1
          }
        done
        touch $out
      '';

  # Lint and tests stay green with a forgotten debug line; only `info`, `warn` and `error` are meant to reach the journal.
  no-debug-logging = pkgs.runCommand "rekta-shell-no-debug-logging" { } ''
    if grep -rnE --include='*.qml' --include='*.js' \
      '\bconsole\.(log|debug|trace|dir|dirxml|table|time[A-Za-z]*|count[A-Za-z]*|assert)\b|(^|[^.A-Za-z0-9_])print\(' \
      ${../shell} ${../settings} ${../lockscreen} ${../splash}; then
      echo "debug output left in the code: use console.info, console.warn or console.error for output that is meant to stay" >&2
      exit 1
    fi
    touch $out
  '';

  # Window-level behaviour no unit test can instantiate: the open Start lies over the bar without moving it, and
  # a toast keeps its own surface on the overlay layer above the Start.
  start-covers-the-bar = pkgs.runCommand "rekta-shell-start-covers-the-bar" { } ''
    if grep 'readonly property bool away:' ${../shell/Bar.qml} | grep startOpen >/dev/null; then
      echo "Bar.away must not depend on the open Start" >&2
      exit 1
    fi
    grep -q 'WlrLayershell.layer: stepsBack ? WlrLayer.Top : WlrLayer.Overlay' ${../shell/Toasts.qml}
    grep -q 'value: panel.floatOpen && !panel.startOpen' ${../shell/Bar.qml}
    touch $out
  '';

  # The bar's window no unit test can instantiate either: a toast counts "meldungen" in sight only once it shows, not
  # while it waits, back from "mehr", for the others to make room (tst_appbar.qml holds what `showing` means).
  count-in-sight = pkgs.runCommand "rekta-shell-count-in-sight" { } ''
    if ! grep -qF 'value: !panel.away && bell.showing' ${../shell/Bar.qml}; then
      echo "Bar.qml: the toaster's countInSight must follow bell.showing, so a held \"meldungen\" is not in sight" >&2
      exit 1
    fi
    touch $out
  '';

  # Wiring no unit test can instantiate: the storage word follows the notice, its press and the banner's remedy both run
  # the notice's action, and the banner's keyboard route and its list of the bar's words come from the shell's own parts.
  storage-word = pkgs.runCommand "rekta-shell-storage-word" { } ''
    [ "$(grep -c '^        storageFull: system.storageFull$' ${../shell/services/SystemState.qml})" = 2 ]
    [ "$(grep -c '^        storageRemedy: system.storageRemedy$' ${../shell/services/SystemState.qml})" = 2 ]
    [ "$(grep -c 'onCleanUp: notifications.board.cleanUp()$' ${../shell/shell.qml})" = 2 ]
    grep -qF 'if (word.opens === "storage")' ${../shell/Bar.qml}
    grep -qF 'banner: systemBanner' ${../shell/shell.qml}
    grep -qF 'barWords: bars.instances.find(bar => bar.modelData === primary.screen)?.saidWords ?? []' ${../shell/shell.qml}
    touch $out
  '';

  # Wiring no unit test can instantiate: the jobs of programs come to the board only in the rekta session (tst_jobviews.qml
  # holds what JobViews does), and what the board says of a toast and of a failed job reaches the shell's sounds.
  jobs-wiring = pkgs.runCommand "rekta-shell-jobs-wiring" { } ''
    grep -qF 'sessionDesktop: Quickshell.env("XDG_SESSION_DESKTOP") ?? ""' ${../shell/services/Notifications.qml}
    grep -qF 'noticeBoard.arrive(job);' ${../shell/services/Notifications.qml}
    grep -qF 'onSounding: notification => notifications.sounding(notification)' ${../shell/services/Notifications.qml}
    grep -qF 'onWorkFailed: notifications.workFailed()' ${../shell/services/Notifications.qml}
    grep -qF 'onSounding: notification => sounds.board.arrived(notification)' ${../shell/shell.qml}
    grep -qF 'onWorkFailed: sounds.board.refused()' ${../shell/shell.qml}
    touch $out
  '';

  # Wiring no unit test can instantiate: the notifications come from the shell's own server and are kept in the session's
  # runtime directory (tst_noticeserver.qml holds what the parts do); Quickshell's service would start its watcher again.
  notices-wiring = pkgs.runCommand "rekta-shell-notices-wiring" { } ''
    if grep -rnF --include='*.qml' 'Quickshell.Services.Notifications' ${../shell} ${../settings} ${../lockscreen} ${../splash}; then
      echo "notifications come from NoticeServer, not from Quickshell's service" >&2
      exit 1
    fi
    file=${../shell/services/Notifications.qml}
    grep -qF 'readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") ?? ""' "$file"
    grep -qF 'path: notifications.runtimeDir && `${"$"}{notifications.runtimeDir}/rekta-shell/notices`' "$file"
    grep -qF 'sessionId: Quickshell.env("XDG_SESSION_ID") ?? ""' "$file"
    [ "$(grep -cF 'sessionDesktop: notifications.sessionDesktop' "$file")" = 2 ]
    grep -qF 'onArrived: notice => noticeBoard.arrive(notice)' "$file"
    grep -qF 'Component.onCompleted: keeper.start()' "$file"
    touch $out
  '';

  # Wiring no unit test can instantiate: the session level's name comes from the environment's USER, which the nested
  # session leaves out of its allow-list, so it falls back to an empty name there.
  panel-user-name = pkgs.runCommand "rekta-shell-panel-user-name" { } ''
    grep -qF 'userName: Quickshell.env("USER") ?? ""' ${../shell/ControlPanel.qml} || {
      echo "ControlPanel.qml: the session level's name must come from Quickshell.env(\"USER\") with an empty fallback" >&2
      exit 1
    }
    touch $out
  '';

  # Wiring no unit test can instantiate (a PanelWindow needs a compositor): the side panel's surface stays mapped while
  # the panel is away, as the Start's does, so opening it builds no window (and no renderer) in the frames of the way in.
  # Away it takes no input and no keys, and under a full-screen window it is unmapped.
  panel-surface-stays-mapped = pkgs.runCommand "rekta-shell-panel-surface-stays-mapped" { } ''
    grep -xF '    visible: shownOn !== null && (panel.open || !windows.fullScreenOn(shownOn))' ${../shell/ControlPanel.qml} >/dev/null || {
      echo "ControlPanel.qml: the surface must stay mapped while the panel is away, except under a full-screen window" >&2
      exit 1
    }
    mask="$(awk '/^    mask: Region \{$/ { in_block = 1 } in_block { print } in_block && /^    \}$/ { exit }' ${../shell/ControlPanel.qml})"
    [ "$mask" = "$(printf '    mask: Region {\n        item: panel.open ? panel : null\n    }')" ] || {
      echo "ControlPanel.qml: a surface kept mapped must let every input through while the panel is away" >&2
      exit 1
    }
    grep -xF '    WlrLayershell.keyboardFocus: panel.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None' ${../shell/ControlPanel.qml} >/dev/null || {
      echo "ControlPanel.qml: a surface kept mapped must ask for the keyboard only while the panel is open" >&2
      exit 1
    }
    grep -A4 -xF '        id: sidePanel' ${../shell/shell.qml} | grep -qxF '        windows: running' || {
      echo "shell.qml: the side panel needs the running windows to give way to a full-screen one" >&2
      exit 1
    }
    grep -xF '    readonly property bool panelOpenHere: controlPanel.shownFacet >= 0 && controlPanel.screen === modelData' ${../shell/Bar.qml} >/dev/null || {
      echo "Bar.qml: popups of the bar step back for a panel that shows, not for its surface that stays mapped" >&2
      exit 1
    }
    touch $out
  '';

  # Wiring no unit test can instantiate: the side panel keeps the sizes of its tiles in the user's settings, which the
  # shell may write (tst_settings.qml and tst_panel.qml hold what Layers and Controls make of them).
  panel-tile-sizes-wiring = pkgs.runCommand "rekta-shell-panel-tile-sizes-wiring" { } ''
    grep -qF 'writableKeys: ["panelWide", "tilingWide", "tilingTall"]' ${../shell/shell.qml} || {
      echo "shell.qml: the shell must be allowed to write panelWide, the sizes of the panel's tiles, and the arrangements its shortcut switches, and nothing else" >&2
      exit 1
    }
    for wiring in 'wide: surface.settings.value("panelWide")' 'wideReason: surface.settings.faultWord' 'floats: panel.floatLayer' 'toaster: surface.toaster'; do
      grep -qF "$wiring" ${../shell/ControlPanel.qml} || {
        echo "ControlPanel.qml: the controls lack \"$wiring\"" >&2
        exit 1
      }
    done
    grep -xF '            onSizeChosen: (area, columns) => PanelTiles.write(surface.settings, area, columns)' ${../shell/ControlPanel.qml} >/dev/null || {
      echo "ControlPanel.qml: a size chosen in the panel must be written through PanelTiles.write, which keeps the other tiles" >&2
      exit 1
    }
    grep -A4 -xF '        id: sidePanel' ${../shell/shell.qml} | grep -qF 'toaster: toasts.toaster' || {
      echo "shell.qml: the side panel needs the toasts' toaster for the undo of a size" >&2
      exit 1
    }
    touch $out
  '';

  # Wiring no unit test can instantiate: the shell and the settings app both take the accent their settings' ground
  # brings and the theme they name (tst_skyaccent.qml and tst_dusk.qml hold what Layers and Prefs make of them).
  colours-follow-the-settings = pkgs.runCommand "rekta-shell-colours-follow-the-settings" { } ''
    for file in ${../shell/shell.qml} ${../settings/shell.qml}; do
      for name in accent theme; do
        grep -B1 -xF "        value: settingsFiles.$name" "$file" | grep -xF "        property: \"$name\"" >/dev/null || {
          echo "$file: Prefs.$name must follow the $name of the settings" >&2
          exit 1
        }
      done
    done
    touch $out
  '';

  # Wiring no unit test can instantiate: rekta.State1 reads the open surfaces and the keyboard from the shell's own parts,
  # each bar's floating surfaces included (tst_shellstate.qml holds what ShellState makes of them).
  readable-state-wiring = pkgs.runCommand "rekta-shell-readable-state-wiring" { } ''
    shell=${../shell/shell.qml}
    grep -qF "shellState: readableState" $shell
    for name in start controls notifications session key-map clipboard; do
      grep -qF "{ name: \"$name\", open: " $shell || { echo "shell.qml: ShellState must read the surface $name" >&2; exit 1; }
    done
    grep -qF "...[].concat(...bars.instances.map(bar => (bar as Bar).floats))" $shell
    grep -qF "readonly property var floats: [menuPopup, backgroundPopup, calendarPopup].map(" ${../shell/Bar.qml}
    touch $out
  '';

  # Wiring no unit test can instantiate: the clipboard palette opens on no locked screen and over no sheet, goes when another surface takes
  # the keyboard, and gives it back to the Start only once its window has gone and no such surface stands.
  clipboard-surface-wiring = pkgs.runCommand "rekta-shell-clipboard-surface-wiring" { } ''
    surface=${../shell/ClipboardSurface.qml}
    shell=${../shell/shell.qml}
    if ! grep -A3 -xF "    onHasKeyboardChanged: {" $surface | grep -A1 -xF "        if (!hasKeyboard)" | grep -qxF "            hide();" ||
      ! grep -qxF "            Component.onDestruction: Qt.callLater(surface.closed)" $surface ||
      [ "$(grep -cE '\bclosed\(\)' $surface)" != 0 ] ||
      ! grep -qxF "        locked: sounds.board.locked" $shell ||
      ! grep -qxF "        sheetOpen: sessionBanner.visible || shortcutList.hasKeyboard" $shell ||
      ! grep -A1 -xF "            if (!clipboardList.open && !sessionBanner.visible && !shortcutList.visible && sidePanel.shownFacet < 0)" $shell | grep -qxF "                start.takeKeyboardBack();"; then
      echo "ClipboardSurface.qml, shell.qml: the palette must go with the keyboard and hand it on once its window has gone" >&2
      exit 1
    fi
    touch $out
  '';

  # Wiring no unit test can instantiate: the Start knows when the side panel has the keyboard, its screen and the current
  # virtual desktop, so closing back hands the keyboard on as KWin would (tst_start.qml holds what StartPlace makes of it).
  start-knows-the-panel-keyboard = pkgs.runCommand "rekta-shell-start-knows-the-panel-keyboard" { } ''
    if ! grep -qxF "        panelHasKeyboard: sidePanel.hasKeyboard" ${../shell/shell.qml} ||
      ! grep -qxF "        panelHasKeyboard: surface.panelHasKeyboard" ${../shell/StartSurface.qml} ||
      ! grep -qxF "        panelOpen: sidePanel.shownFacet >= 0" ${../shell/shell.qml} ||
      ! grep -qxF "        panelOpen: surface.panelOpen" ${../shell/StartSurface.qml} ||
      ! grep -qxF "        panelScreen: sidePanel.shownOn" ${../shell/shell.qml} ||
      ! grep -qxF "        panelScreen: surface.panelScreen" ${../shell/StartSurface.qml} ||
      ! grep -qxF "        desktop: surface.windows.desktop" ${../shell/StartSurface.qml} ||
      ! grep -qxF "    readonly property var desktop: desktopInfo.currentDesktop" ${../shell/services/Windows.qml}; then
      echo "shell.qml, StartSurface.qml: the Start must know the side panel's keyboard and screen, and the desktop" >&2
      exit 1
    fi
    touch $out
  '';

  # The bar's window no unit test can instantiate either: its middle shows MiddleLine's line for the window on its own
  # screen, which holds that window's title to once a second (tst_middleline.qml holds the throttle).
  middle-is-throttled = pkgs.runCommand "rekta-shell-middle-is-throttled" { } ''
    bar=${../shell/Bar.qml}
    if grep -nE '\bMiddle\.(barLine|windowParts)\(' $bar >&2 ||
      ! grep -qF 'readonly property var middleLine: lineOfMiddle.line' $bar ||
      ! grep -qF 'parts: panel.middleLine.parts' $bar ||
      ! grep -qxF '        front: panel.front' $bar; then
      echo "Bar.qml: the middle must show MiddleLine's line for this screen's window, or its title follows unthrottled" >&2
      exit 1
    fi
    touch $out
  '';

  # The bar's running things no unit test can instantiate in it: the windows used last on its own screen, as many as
  # Rekta allows, with that screen's window in front, and the middle says the title alone while that window stands
  # among them (tst_windows.qml holds recentOn and frontOn, tst_runningcontrols.qml and tst_middleline.qml the rest).
  # The task model stays unsorted, which its stand-in cannot show.
  running-things-wiring = pkgs.runCommand "rekta-shell-running-things-wiring" { } ''
    bar=${../shell/Bar.qml}
    for line in \
      "    readonly property var recent: windows?.recentOn(modelData, Geometry.appBarRecentRuns) ?? []" \
      "        frontNamed: panel.recent.includes(panel.front)" \
      "            windows: panel.recent" \
      "    readonly property var front: windows?.frontOn(modelData) ?? null" \
      "            front: panel.front"; do
      grep -qxF "$line" $bar || { echo "Bar.qml: must have $line" >&2; exit 1; }
    done
    windows=${../shell/services/Windows.qml}
    grep -qxF "        sortMode: TaskManager.TasksModel.SortDisabled" $windows || {
      echo "Windows.qml: the task model must keep its rows unsorted, or a row takes another window on every switch" >&2
      exit 1
    }
    touch $out
  '';

  # Wiring no unit test can instantiate: the shell tells rekta-fadeback the see-through windows the settings choose
  # (tst_seethroughwindows.qml holds what it sends), and the turnstile's window (org.kde.kwin brings no types) turns
  # showing as much of itself as rekta-fadeback draws of it (tst_seethrough.qml holds SeeThrough.shownOf). The effect
  # reads the blur's passes and offset from the Rekta module by name (tst_seethrough.qml holds the two) and blurs
  # behind a window as it draws it, with the screen's paint region grown first.
  see-through-wiring = pkgs.runCommand "rekta-shell-see-through-wiring" { } ''
    shell=${../shell/shell.qml}
    for line in "effect: fadeBackEffect" "chosen: settingsFiles.value(\"seeThrough\")" "step: settingsFiles.value(\"seeThroughStep\")"; do
      grep -qxF "        $line" $shell || { echo "shell.qml: SeeThroughWindows must have $line" >&2; exit 1; }
    done
    window=${../kwin/effects/rekta-turnstile/contents/ui/TurningWindow.qml}
    if ! grep -qxF "    opacity: presence * SeeThrough.shownOf(window)" $window ||
      ! grep -A1 -xF "                    target: part" $window | grep -qxF "                    property: \"presence\""; then
      echo "TurningWindow.qml: a part must show its arrival times as much of its window as rekta-fadeback draws" >&2
      exit 1
    fi
    rules=${../kwin/fadeback/seethrough.cpp}
    for name in blurPasses blurOffset; do
      grep -qF "rules->property(\"$name\")" $rules || { echo "seethrough.cpp: the blur must read $name from the Rekta module" >&2; exit 1; }
    done
    effect=${../kwin/fadeback/fadeback.cpp}
    for call in "m_seeThrough.withWholeBlurs(screen, viewport, deviceRegion, stepped)" "m_seeThrough.blurBehind(renderTarget, viewport, w, data, deviceRegion)"; do
      grep -qF "$call" $effect || { echo "fadeback.cpp: must call $call" >&2; exit 1; }
    done
    if ! grep -A1 -F "m_seeThrough.beginScreen(windowsYield(), [this](EffectWindow *w) {" $effect |
      grep -qxF "        return stepsBack(w) ? w->screen() : nullptr;"; then
      echo "fadeback.cpp: a window must hide only windows that step back about the same screen as it" >&2
      exit 1
    fi
    touch $out
  '';

  qmllint = pkgs.runCommand "rekta-shell-qmllint" { LANG = "C.UTF-8"; } ''
    find ${qml} -name '*.qml' -print0 | xargs -0 ${pkgs.lib.getExe rekta-qmllint} -I ${qml}/shell -I ${qml}/tests/stand-ins
    touch $out
  '';

  # qmllint's JSON report carries the "Did you mean" lines and messages without a line; rekta-qmllint must print both.
  qmllint-report = pkgs.runCommand "rekta-shell-qmllint-report" { LANG = "C.UTF-8"; } ''
    lint=${pkgs.lib.getExe rekta-qmllint}
    # Runs the wrapper with stderr in $1.log and fails unless it exits with $2.
    expect_status() {
      local log=$1 want=$2 got=0
      shift 2
      "$lint" "$@" > "$log.out" 2> "$log.log" || got=$?
      [ "$got" = "$want" ] || { cat "$log.log"; echo "$*: exit $got, expected $want" >&2; exit 1; }
    }
    cat > typo.qml <<'QML'
    import QtQuick
    Item {
        property int fooBar: 1
        Component.onCompleted: console.log(fooBarr)
    }
    QML
    cat > clean.qml <<'QML'
    import QtQuick
    Item {}
    QML
    expect_status typo 255 typo.qml
    grep -qF 'Did you mean "fooBar"?' typo.log || { cat typo.log; echo "suggestion missing" >&2; exit 1; }
    expect_status missing 255 missing.qml
    grep -q '^missing.qml: warning: Failed to open' missing.log || { cat missing.log; echo "location-less message wrong" >&2; exit 1; }
    expect_status clean 0 clean.qml
    expect_status help 0 --help
    grep -q '^Usage: qmllint' help.out
    expect_status version 0 --version
    grep -q 'qmllint' version.out
    touch $out
  '';

  # The Plymouth themes and the sounds are written from the same tokens, so a token change that leaves them behind fails
  # here too.
  tokens-drift =
    pkgs.runCommand "rekta-shell-tokens-drift" { nativeBuildInputs = [ pkgs.nodejs ]; }
      ''
        node ${../scripts/generate-tokens.mjs} ${dist} ${../shell} --check
        for theme in rekta rekta-light; do
          diff -r ${plymouth-themes}/$theme ${../plymouth}/$theme \
            || { echo "plymouth/$theme differs from the tokens. Regenerate it with: nix run .#tokens" >&2; exit 1; }
        done
        diff -r --no-dereference ${sounds} ${../sounds/rekta} \
          || { echo "sounds/rekta differs from the tokens. Regenerate it with: nix run .#tokens" >&2; exit 1; }
        touch $out
      '';

  # A toast sounds once: a sound of its own where there is one, what a KDE program plays itself, else Rekta's figure.
  a-toast-sounds-once = pkgs.runCommand "rekta-shell-a-toast-sounds-once" { } ''
    sh ${../tests/play-sound.sh} ${../shell/Notices/play-sound.sh}
    touch $out
  '';

  # The tests measure Rekta's own picture against Rekta's own numbers, so their copies follow the pinned Rekta.
  rekta-sky-samples = pkgs.runCommand "rekta-shell-rekta-sky-samples" { } ''
    cmp ${self.inputs.rekta-design}/site/sky.webp ${../tests/pictures/rekta-sky.webp}
    cmp ${self.inputs.rekta-design}/site/sky.json ${../tests/pictures/rekta-sky.json}
    touch $out
  '';

  # Rekta names the file by its source and hash in its NOTICE; the shell keeps the very same bytes and its own NOTICE names them too.
  rekta-figtree =
    let
      figtree = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-figtree;
      fontHash = "26ad3db9b31ff7dde67a91ff515d022d2f495cd506590699cf264f0bfe6fb714";
      licenceHash = "140d37233e7f3ce7313798befa9600893bcceaf41a55fa0fa5ad52f7f657a268";
      source = "979fa3c1cbe8271f2e435dc57a78d35e46944159";
    in
    pkgs.runCommand "rekta-shell-rekta-figtree" { } ''
      cd ${figtree}/share
      echo "${fontHash}  fonts/truetype/Figtree[wght].ttf" | sha256sum -c -
      echo "${licenceHash}  licenses/rekta-figtree/OFL.txt" | sha256sum -c -
      echo "${fontHash}  ${../fonts/figtree}/Figtree[wght].ttf" | sha256sum -c -
      echo "${licenceHash}  ${../fonts/figtree/OFL.txt}" | sha256sum -c -
      for fact in ${fontHash} ${licenceHash} ${source}; do
        grep -qF "$fact" ${../NOTICE} || { echo "NOTICE does not name $fact" >&2; exit 1; }
      done
      touch $out
    '';

  generator-tests =
    pkgs.runCommand "rekta-shell-generator-tests"
      {
        nativeBuildInputs = [
          pkgs.nodejs
          pkgs.imagemagick
        ];
      }
      ''
        export HOME="$TMPDIR"
        REKTA_DESIGN_DIST=${dist} node --test ${../scripts}/generate-tokens.test.mjs
        REKTA_DESIGN_DIST=${dist} FIGTREE_LIGHT=${figtreeLight} PLYMOUTH_TEMPLATE=${../plymouth/rekta.script.in} \
          node --test ${../scripts}/generate-plymouth.test.mjs
        REKTA_DESIGN_DIST=${dist} FREEDESKTOP_SOUNDS=${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop \
          node --test ${../scripts}/generate-sounds.test.mjs
        touch $out
      '';

  # The themes in Plymouth itself, on virtual screens: it needs a user namespace to run as the root it insists on. A sandbox
  # without them (GitHub's runners restrict them) skips it: $out says ran or skipped, and the CI turns skipped into a warning.
  plymouth-boot =
    pkgs.runCommand "rekta-shell-plymouth-boot"
      {
        nativeBuildInputs = [
          pkgs.nodejs
          pkgs.imagemagick
          pkgs.util-linux
          (pkgs.callPackage ./plymouth-shot.nix { })
        ];
      }
      ''
        export HOME="$TMPDIR"
        if ! unshare -Ur true 2>/dev/null; then
          echo "plymouth-boot: SKIPPED, this build sandbox allows no user namespaces" >&2
          echo skipped > $out
          exit 0
        fi
        REKTA_DESIGN_DIST=${dist} PLYMOUTH_THEMES=${../plymouth} node --test ${../scripts}/plymouth-boot.test.mjs
        echo ran > $out
      '';

  qml-tests = pkgs.callPackage ./qml-tests.nix {
    inherit rekta-shell qml;
    inherit (self.packages.${pkgs.stdenv.hostPlatform.system}) rekta-backgrounds rekta-figtree;
  };

  start-file =
    pkgs.runCommand "rekta-shell-start-file"
      {
        nativeBuildInputs = [
          rekta-shell.quickshell
          pkgs.dbus
          pkgs.diffutils
        ];
        QML_IMPORT_PATH = "${qml}/shell";
      }
      ''
        dbus-run-session --config-file=${pkgs.dbus}/share/dbus-1/session.conf -- sh ${qml}/tests/startfile.sh
        touch $out
      '';

  nixos-module =
    let
      # The kind of system the module is imported into, so the comparison sees what it could change there:
      # the display manager's sessions, user units and Plasma's own packages.
      plasma = {
        services.desktopManager.plasma6.enable = true;
        services.displayManager.sddm.enable = true;
      };
      module = self.nixosModules.default;
      enable = {
        programs.rekta-shell.enable = true;
      };
      enabled = system [
        plasma
        module
        enable
      ];
      withBackground =
        background:
        system [
          plasma
          module
          enable
          { programs.rekta-shell.background = background; }
        ];
      withDensity =
        density:
        system [
          plasma
          module
          enable
          { programs.rekta-shell.density = density; }
        ];
      withSettings =
        settings:
        system [
          plasma
          module
          enable
          { programs.rekta-shell = settings; }
        ];
      withoutPlasma = system [
        module
        enable
      ];
    in
    assert lib.assertMsg (
      toplevel [ plasma ] == toplevel [
        plasma
        module
      ]
    ) "importing the NixOS module with its defaults changed the system";
    assert lib.assertMsg (
      toplevel [ plasma ] == toplevel [
        plasma
        module
        { programs.rekta-shell.background = "sky"; }
      ]
    ) "the background option changed a system that does not enable the module";
    assert lib.assertMsg
      (
        toplevel [ plasma ] == toplevel [
          plasma
          module
          { programs.rekta-shell.background = "picture"; }
        ]
      )
      "the background picture without a path changed or stopped a system that does not enable the module";
    assert lib.assertMsg (pictureWithoutPathStops (withBackground "picture")
      .assertions) "the background picture without a path does not stop the build with what to set";
    assert lib.assertMsg (
      !pictureWithoutPathStops
        (withSettings {
          background = "picture";
          backgroundPicture = /srv/pictures/lake.jpg;
        }).assertions
    ) "the background picture with its path stops the build";
    assert lib.assertMsg (
      toplevel [ plasma ] == toplevel [
        plasma
        module
        { programs.rekta-shell.density = "comfortable"; }
      ]
    ) "the density option changed a system that does not enable the module";
    assert lib.assertMsg
      (
        toplevel [ plasma ] == toplevel [
          plasma
          module
          {
            programs.rekta-shell = {
              searchEscape = "back";
              showRecent = false;
              sounds = false;
              contrast = "more";
              transparency = "reduce";
              ground = "black";
              skyAccent = "himmel";
              theme = "dusk";
            };
          }
        ]
      )
      "the Start, contrast, transparency, ground, sky accent or theme options changed a system that does not enable the module";
    assert lib.assertMsg (
      toplevel [ plasma ] == toplevel [
        plasma
        module
        { programs.rekta-shell.installFont = false; }
      ]
    ) "the installFont option changed a system that does not enable the module";
    assert lib.assertMsg (
      toplevel [ plasma ] == toplevel [
        plasma
        module
        {
          programs.rekta-shell.tiling = {
            enable = true;
            settings.screenGapBetween = 4;
          };
        }
      ]
    ) "the tiling options changed a system that does not enable the module";
    assert lib.assertMsg (
      enabled.system.build.toplevel.drvPath == (withSettings { tiling.settings.screenGapBetween = 4; })
      .system.build.toplevel.drvPath
    ) "tiling settings without tiling.enable changed the system";
    assert lib.assertMsg (
      toplevel [ plasma ] == toplevel [
        plasma
        module
        {
          programs.rekta-shell.tiling = {
            wide = "columns";
            tall = "halves";
            gap = "narrow";
          };
        }
      ]
    ) "the choice of tiling changed a system that does not enable the module";
    assert lib.assertMsg (lib.all
      (
        tiling: !(builtins.tryEval (withSettings { inherit tiling; }).system.build.toplevel.drvPath).success
      )
      [
        { wide = "top"; }
        { tall = "left"; }
        { gap = "4"; }
      ]
    ) "a value the choice of tiling does not have does not stop the build";
    assert lib.assertMsg (
      !lib.any (package: lib.getName package == "krohnkite") enabled.environment.systemPackages
      && lib.any (package: lib.getName package == "krohnkite") tiledSystem.environment.systemPackages
    ) "Krohnkite is not installed exactly with the tiling option";
    assert lib.assertMsg (removedOptionStops
      (withSettings { startTempo = "rekta"; }).assertions
    ) "a start tempo set in the NixOS module does not stop the build with the reason";
    assert lib.assertMsg (lib.any (
      package: lib.getName package == "rekta-figtree"
    ) enabled.fonts.packages) "the enabled NixOS module does not install Figtree";
    assert lib.assertMsg (
      !lib.any (package: lib.getName package == "rekta-figtree")
        (withSettings { installFont = false; }).fonts.packages
    ) "installFont = false still installs Figtree";
    assert lib.assertMsg (lib.elem "rekta" enabled.services.displayManager.sessionData.sessionNames)
      "the enabled NixOS module does not register the rekta session";
    assert lib.assertMsg (lib.elem enabled.programs.rekta-shell.package enabled.systemd.packages)
      "the enabled NixOS module does not hand its package to systemd";
    assert lib.assertMsg
      (lib.elem enabled.programs.rekta-shell.package enabled.environment.systemPackages)
      "the enabled NixOS module leaves its package out of the system's packages";
    assert lib.assertMsg (
      lib.any (package: lib.getName package == "rekta-backgrounds") enabled.environment.systemPackages
      && lib.elem "/share/wallpapers" enabled.environment.pathsToLink
      && lib.elem "/share/sounds" enabled.environment.pathsToLink
    ) "the enabled NixOS module leaves the picture of the ground sky off the system's data path";
    assert lib.assertMsg (lib.any (
      a: !a.assertion && lib.hasInfix "plasma6" a.message
    ) withoutPlasma.assertions) "the NixOS module accepts a system without Plasma 6";
    pkgs.runCommand "rekta-shell-nixos-module" { } ''
      test "$(${enabled.programs.rekta-shell.package}/bin/rekta-shell --version)" = "$(${versioned}/bin/rekta-shell --version)"
      # The wrapper names the package's defaults file, and the option's value stands in it.
      names_defaults() {
        if ! grep -q "REKTA_DEFAULTS=.$1/share/rekta-shell/defaults.json." "$1/bin/.rekta-shell-wrapped" ||
          ! grep -qF "\"background\":\"$2\"" "$1/share/rekta-shell/defaults.json"; then
          echo "the module's package does not carry background $2 as its default" >&2
          exit 1
        fi
        # The splash reads the same defaults, so it stands on the ground the shell fades in on.
        if ! grep -qF "\"$1/share/rekta-shell/defaults.json\"" "$1/libexec/rekta-ksplash"; then
          echo "the module's rekta-ksplash does not hand the splash the defaults file" >&2
          exit 1
        fi
      }
      for unit in ${lib.escapeShellArgs userUnits}; do
        test -f ${
          enabled.environment.etc."systemd/user".source
        }/$unit || { echo "the enabled module leaves $unit out of /etc/systemd/user" >&2; exit 1; }
      done
      names_defaults ${(enabled.programs.rekta-shell.package).unversioned} solid
      names_defaults ${((withBackground "rekta").programs.rekta-shell.package).unversioned} rekta
      names_defaults ${((withBackground "sky").programs.rekta-shell.package).unversioned} sky
      # A path literal, which Nix would copy into the store if it were interpolated.
      picture=${
        (withSettings {
          background = "picture";
          backgroundPicture = /srv/pictures/lake.jpg;
        }).programs.rekta-shell.package.unversioned
      }
      names_defaults $picture picture
      grep -qF '"backgroundPicture":"/srv/pictures/lake.jpg"' $picture/share/rekta-shell/defaults.json || {
        echo "the module's package does not carry the picture's path as written" >&2
        exit 1
      }
      if grep -q density ${enabled.programs.rekta-shell.package}/share/rekta-shell/defaults.json; then
        echo "the module names a density without being asked to" >&2
        exit 1
      fi
      grep -qF "\"density\":\"comfortable\"" ${(withDensity "comfortable").programs.rekta-shell.package}/share/rekta-shell/defaults.json || {
        echo "the density option is not in the package defaults" >&2
        exit 1
      }
      defaults=${enabled.programs.rekta-shell.package}/share/rekta-shell/defaults.json
      if grep -q backgroundPicture $defaults; then
        echo "the module names a picture without being asked to" >&2
        exit 1
      fi
      if grep -q tiling $defaults; then
        echo "the module names a choice of tiling without being asked to" >&2
        exit 1
      fi
      tiling=${
        (withSettings {
          tiling = {
            wide = "columns";
            tall = "halves";
            gap = "narrow";
          };
        }).programs.rekta-shell.package
      }/share/rekta-shell/defaults.json
      grep -qF '"tilingGap":"narrow","tilingTall":"halves","tilingWide":"columns"' $tiling || {
        echo "the choice of tiling is not in the package defaults" >&2
        exit 1
      }
      if grep -q -e searchEscape -e showRecent -e sounds -e contrast -e transparency -e '"ground"' -e skyAccent -e theme $defaults; then
        echo "the module names a search escape, showRecent, sounds, contrast, transparency, ground, sky accent or theme without being asked to" >&2
        exit 1
      fi
      # The picture sky brings its theme dusk, unless the configuration names a theme.
      grep -qF '"theme":"dusk"' ${((withBackground "sky").programs.rekta-shell.package).unversioned}/share/rekta-shell/defaults.json || {
        echo "the background sky without a theme does not make dusk the default" >&2
        exit 1
      }
      if grep -q theme ${((withBackground "rekta").programs.rekta-shell.package).unversioned}/share/rekta-shell/defaults.json; then
        echo "a background other than sky brings a theme" >&2
        exit 1
      fi
      grep -qF '"theme":"system"' ${
        (withSettings {
          background = "sky";
          theme = "system";
        }).programs.rekta-shell.package
      }/share/rekta-shell/defaults.json || {
        echo "a theme named beside the background sky does not hold" >&2
        exit 1
      }
      chosen=${
        (withSettings {
          searchEscape = "back";
          showRecent = false;
          sounds = false;
          contrast = "more";
          transparency = "reduce";
          ground = "black";
          skyAccent = "himmel";
          theme = "dusk";
        }).programs.rekta-shell.package
      }/share/rekta-shell/defaults.json
      grep -qF '"searchEscape":"back"' $chosen && grep -qF '"showRecent":false' $chosen && grep -qF '"sounds":false' $chosen && grep -qF '"contrast":"more"' $chosen && grep -qF '"transparency":"reduce"' $chosen && grep -qF '"ground":"black"' $chosen && grep -qF '"skyAccent":"himmel"' $chosen && grep -qF '"theme":"dusk"' $chosen || {
        echo "the search escape, showRecent, sounds, contrast, transparency, ground, sky accent or theme option is not in the package defaults" >&2
        exit 1
      }
      # With both modules on, whichever rekta-settings comes first in PATH names the same defaults.
      profile=${
        (homeConfig [
          { programs.rekta-shell.enable = true; }
        ]).programs.rekta-shell.package.unversioned
      }
      system=${enabled.programs.rekta-shell.package.unversioned}
      for package in $profile $system; do
        grep -q "REKTA_DEFAULTS=.$system/share/rekta-shell/defaults.json." $package/bin/.rekta-settings-wrapped || {
          echo "$package/bin/rekta-settings does not name the system's defaults.json" >&2
          exit 1
        }
      done
      if grep -q REKTA_DEFAULTS ${rekta-shell}/bin/.rekta-shell-wrapped; then
        echo "the package without defaults names a defaults file" >&2
        exit 1
      fi
      touch $out
    '';

  # The boot splash's data: the checked-in themes with this package's own directory in their descriptors, Rekta's own font
  # file, and a directory shallow enough for the descriptor's ../ chain to reach the root of the file system.
  rekta-plymouth =
    let
      package = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-plymouth;
      rektaFonts = "${self.inputs.rekta-design}/core/fonts";
    in
    pkgs.runCommand "rekta-shell-rekta-plymouth" { } ''
      for theme in rekta rekta-light; do
        dir=${package}/share/plymouth/themes/$theme
        diff -r -x $theme.plymouth ${../plymouth}/$theme $dir
        sed "s|/usr/share/plymouth/themes|${package}/share/plymouth/themes|" ${../plymouth}/$theme/$theme.plymouth > expected.plymouth
        diff expected.plymouth $dir/$theme.plymouth
        for descriptor in ${../plymouth}/$theme/$theme.plymouth $dir/$theme.plymouth; do
          levels=$(sed -n 's/^ImageDir=//p' $descriptor | tr -cd / | wc -c)
          up=$(sed -n 's/^logo_file=//p' $descriptor | grep -o '\.\./' | wc -l)
          test "$levels" -le "$up" || { echo "$descriptor: the image directory is $levels levels deep, ../ goes up $up" >&2; exit 1; }
        done
      done
      cmp ${rektaFonts}/figtree-400.ttf ${package}/share/rekta-plymouth/figtree-400.ttf
      cmp ${rektaFonts}/OFL.txt ${package}/share/licenses/rekta-plymouth/OFL.txt
      touch $out
    '';

  # The NixOS option for the boot splash: off it changes nothing, on it sets the theme, its package and Rekta's font as
  # defaults that a setting of the person's own beats, and NixOS's initrd finds the theme with the directory it needs.
  nixos-module-plymouth =
    let
      module = self.nixosModules.default;
      package = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-plymouth;
      enable = {
        programs.rekta-shell.plymouth.enable = true;
      };
      enabled = system [
        module
        enable
      ];
      withTheme =
        theme:
        system [
          module
          enable
          { programs.rekta-shell.plymouth.theme = theme; }
        ];
      own = system [
        module
        enable
        {
          boot.plymouth = {
            enable = false;
            theme = "breeze";
            themePackages = [ ];
            font = "/srv/fonts/own.ttf";
          };
        }
      ];
      withLuks = [
        module
        { boot.initrd.luks.devices.root.device = "/dev/disk/by-uuid/00000000-0000-0000-0000-000000000000"; }
      ];
      warningsOf = modules: (system modules).warnings;
      # plymouth itself from the cache: only the themes' own derivation is built here.
      initrd =
        theme:
        (system [
          module
          enable
          {
            programs.rekta-shell.plymouth.theme = theme;
            boot.initrd.systemd.enable = true;
            boot.plymouth.package = pkgs.plymouth;
          }
        ]).boot.initrd.systemd.contents;
    in
    assert lib.assertMsg (
      toplevel [ ] == toplevel [ module ]
    ) "importing the NixOS module changed a system with the boot splash options at their defaults";
    assert lib.assertMsg (
      toplevel [ ] == toplevel [
        module
        { programs.rekta-shell.plymouth.theme = "light"; }
      ]
    ) "the boot splash's theme changed a system that does not enable the boot splash";
    assert lib.assertMsg (
      toplevel [ ] == toplevel [
        module
        { programs.rekta-shell.enable = false; }
      ]
    ) "the session's option changed a system that does not enable the module";
    assert lib.assertMsg (!(system [ module ]).boot.plymouth.enable) "the boot splash is on by default";
    assert lib.assertMsg enabled.boot.plymouth.enable
      "the boot splash option does not turn Plymouth on";
    assert lib.assertMsg (
      lib.length (warningsOf (withLuks ++ [ enable ])) == 1
      && lib.hasInfix "no passphrase field" (lib.head (warningsOf (withLuks ++ [ enable ])))
    ) "the boot splash on an encrypted system does not warn, once, that it has no passphrase field";
    assert lib.assertMsg (
      warningsOf (withLuks ++ [ enable ]) != warningsOf withLuks
      && !lib.any (lib.hasInfix "no passphrase field") (warningsOf withLuks)
      && !lib.any (lib.hasInfix "no passphrase field") (warningsOf [
        module
        enable
      ])
    ) "the passphrase warning shows without the boot splash or without an encrypted device";
    assert lib.assertMsg (lib.all (
      a: a.assertion
    ) enabled.assertions) "the boot splash alone, without the session, fails an assertion";
    assert lib.assertMsg (
      enabled.boot.plymouth.theme == "rekta"
    ) "the boot splash is not dark by default";
    assert lib.assertMsg (
      (withTheme "light").boot.plymouth.theme == "rekta-light"
    ) "the theme light does not name rekta-light";
    assert lib.assertMsg (lib.elem package enabled.boot.plymouth.themePackages)
      "the theme package is not handed to NixOS";
    assert lib.assertMsg (
      enabled.boot.plymouth.font == "${package}/share/rekta-plymouth/figtree-400.ttf"
    ) "the font is not Rekta's figtree-400.ttf";
    assert lib.assertMsg (
      !own.boot.plymouth.enable
      && own.boot.plymouth.theme == "breeze"
      && !lib.elem package own.boot.plymouth.themePackages
      && own.boot.plymouth.font == "/srv/fonts/own.ttf"
    ) "a boot.plymouth setting of the person's own does not win";
    pkgs.runCommand "rekta-shell-nixos-module-plymouth" { } ''
      check() {
        themes=$1; fonts=$2; theme=$3
        descriptor=$themes/$theme/$theme.plymouth
        image_dir=$(sed -n 's/^ImageDir=//p' $descriptor)
        test "$image_dir" = "$themes/$theme" || { echo "$descriptor: ImageDir is $image_dir, not $themes/$theme" >&2; exit 1; }
        test "$(sed -n 's/^ScriptFile=//p' $descriptor)" = "$themes/$theme/$theme.script"
        test -f $image_dir/word.png
        levels=$(printf %s "$image_dir" | tr -cd / | wc -c)
        up=$(sed -n 's/^logo_file=//p' $descriptor | grep -o '\.\./' | wc -l)
        test "$levels" -le "$up" || { echo "$descriptor: the image directory is $levels levels deep, ../ goes up $up" >&2; exit 1; }
        cmp ${self.inputs.rekta-design}/core/fonts/figtree-400.ttf $fonts/figtree-400.ttf
      }
      check ${(initrd "dark")."/etc/plymouth/themes".source} ${
        (initrd "dark")."/etc/plymouth/fonts".source
      } rekta
      check ${(initrd "light")."/etc/plymouth/themes".source} ${
        (initrd "light")."/etc/plymouth/fonts".source
      } rekta-light
      touch $out
    '';

  home-module =
    let
      enabled = homeConfig [ { programs.rekta-shell.enable = true; } ];
    in
    assert lib.assertMsg (
      (homeConfig [ ]).home.packages == [ ]
    ) "the home-manager module adds packages with its defaults";
    assert lib.assertMsg (lib.elem enabled.programs.rekta-shell.package enabled.home.packages)
      "the enabled home-manager module leaves its package out of home.packages";
    assert lib.assertMsg (lib.any (package: lib.getName package == "rekta-backgrounds")
      enabled.home.packages
    ) "the enabled home-manager module leaves the picture of the ground sky out of home.packages";
    assert lib.assertMsg (
      lib.any (package: lib.getName package == "rekta-figtree") enabled.home.packages
      && enabled.fonts.fontconfig.enable
    ) "the enabled home-manager module does not install Figtree where fontconfig finds it";
    assert lib.assertMsg (
      !lib.any (package: lib.getName package == "rekta-figtree")
        (homeConfig [
          {
            programs.rekta-shell = {
              enable = true;
              installFont = false;
            };
          }
        ]).home.packages
    ) "installFont = false still installs Figtree in the profile";
    assert lib.assertMsg (
      !(homeConfig [
        {
          programs.rekta-shell.enable = true;
          fonts.fontconfig.enable = false;
        }
      ]).fonts.fontconfig.enable
    ) "the home-manager module overrides a user's own fonts.fontconfig.enable = false";
    assert lib.assertMsg (removedOptionStops
      (homeConfig [ { programs.rekta-shell.startTempo = "rekta"; } ]).assertions
    ) "a start tempo set in the home-manager module does not stop the build with the reason";
    assert lib.assertMsg (
      !removedOptionStops (homeConfig [ ]).assertions
    ) "the home-manager module stops a build that sets no start tempo";
    assert lib.assertMsg (pictureWithoutPathStops
      (homeConfig [
        {
          programs.rekta-shell = {
            enable = true;
            background = "picture";
          };
        }
      ]).assertions
    ) "the home-manager module takes the background picture without a path";
    assert lib.assertMsg (
      !pictureWithoutPathStops
        (homeConfig [ { programs.rekta-shell.background = "picture"; } ]).assertions
    ) "the home-manager module stops on the background picture without being enabled";
    pkgs.runCommand "rekta-shell-home-module" { } ''
      test "$(${enabled.programs.rekta-shell.package}/bin/rekta-shell --version)" = "$(${versioned}/bin/rekta-shell --version)"
      touch $out
    '';

  # The Fedora VM's source ISO must list exactly the tracked files, whatever else lies in the checkout.
  fedora-source-iso =
    pkgs.runCommand "rekta-shell-fedora-source-iso"
      {
        nativeBuildInputs = [
          pkgs.git
          pkgs.xorriso
          (pkgs.callPackage ./fedora-source-iso.nix { })
        ];
      }
      ''
        cp -r ${self} repo && chmod -R u+w repo && cd repo
        git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm t
        echo secret > CLAUDE.local.md && echo secret > .privacy-patterns
        echo stray > stray-untracked.txt
        echo uncommitted-change >> README.md
        git ls-files | sort > "$TMPDIR/tracked"
        rekta-fedora-source-iso "$TMPDIR/out.iso"
        xorriso -indev "$TMPDIR/out.iso" -find /src -not -type d 2>/dev/null \
          | sed "s|^'/src/||; s|'\$||" | sort > "$TMPDIR/listed"
        diff "$TMPDIR/tracked" "$TMPDIR/listed"
        if grep -Fx -e CLAUDE.local.md -e .privacy-patterns -e stray-untracked.txt "$TMPDIR/listed"; then echo "untracked file in the ISO" >&2; exit 1; fi
        xorriso -osirrox on -indev "$TMPDIR/out.iso" -extract /src/README.md "$TMPDIR/readme" 2>/dev/null
        cmp README.md "$TMPDIR/readme"
        touch $out
      '';

  # The built version comes from the spec's base plus the commit, in the package's name, its programs and the shell's
  # unit alike; the cached build under it knows only the spec.
  built-version-follows-the-spec = pkgs.runCommand "rekta-shell-built-version-follows-the-spec" { } ''
    base=$(sh ${../packaging/version.sh} base ${../packaging/fedora/rekta-shell.spec})
    test -n "$base"
    version=$(${versioned}/bin/rekta-shell --version)
    echo "$version"
    case $version in
      "rekta-shell $base+"?*) ;;
      *) echo "expected 'rekta-shell $base+<commit>', got '$version'" >&2; exit 1 ;;
    esac
    case ${versioned} in
      *"-rekta-shell-$base+"?*) ;;
      *) echo "the store name ${versioned} does not carry $base and the commit" >&2; exit 1 ;;
    esac
    case ${rekta-shell} in
      *"-rekta-shell-$base"|*"-rekta-shell-$base+"*) ;;
      *) echo "the store name ${rekta-shell} does not carry $base" >&2; exit 1 ;;
    esac
    grep -F "REKTA_VERSION='${"$"}{version#rekta-shell }'" ${versioned}/bin/rekta-shell
    grep -F "REKTA_VERSION='${"$"}{version#rekta-shell }'" ${versioned}/bin/rekta-settings
    grep -Fx "ExecStart=${versioned}/bin/rekta-shell" ${versioned}/lib/systemd/user/rekta-shell.service
    # The cached build, started by hand, reports the spec's version alone.
    test "$(${rekta-shell}/bin/rekta-shell --version)" = "rekta-shell $(sh ${../packaging/version.sh} tag ${../packaging/fedora/rekta-shell.spec})"
    # The starter and the fade-back effect carry the same build version, which the shell compares with the running effect's.
    tag=$(sh ${../packaging/version.sh} tag ${../packaging/fedora/rekta-shell.spec})
    grep -Fx "export REKTA_BUILD_VERSION=\"$tag\"" ${rekta-shell}/bin/.rekta-shell-wrapped
    grep -aF "$tag" ${rekta-shell}/lib/rekta-kwin/plugins/kwin/effects/plugins/rekta-fadeback.so >/dev/null
    touch $out
  '';

  # The packaging scripts are POSIX sh and shellcheck-clean; the one users run on their machines most of all.
  packaging-scripts-shellcheck =
    pkgs.runCommand "rekta-shell-packaging-scripts-shellcheck"
      { nativeBuildInputs = [ pkgs.shellcheck ]; }
      ''
        shellcheck --shell=sh ${../packaging/fedora}/ci-*.sh ${../packaging/fedora/rekta-update} ${../packaging/version.sh} \
          ${../tests/rekta-update.sh}
        touch $out
      '';

  # Every sentence of rekta-update in both languages, in a terminal and in a pipe, with stand-ins for GitHub, rpm, dnf and sudo;
  # Fedora's sh is bash, and dash holds the script to POSIX.
  rekta-update-speaks =
    pkgs.runCommand "rekta-shell-rekta-update-speaks"
      {
        nativeBuildInputs = [
          pkgs.curl
          pkgs.dash
          pkgs.gawk
          pkgs.jq
          pkgs.util-linux
        ];
      }
      ''
        for shell in bash dash; do
          sh ${../tests/rekta-update.sh} ${../packaging/fedora/rekta-update} $shell
        done
        touch $out
      '';

  # rekta-update picks every rekta-shell and Quickshell RPM of the release that matches the system's Fedora version (and none else),
  # checks every download against SHA256SUMS before dnf is called, calls dnf with exactly the right words,
  # gives up on a stalled server with a message, replaces an older Quickshell, leaves KWin and Qt to dnf's solver and explains its refusal,
  # leaves a newer installed version alone,
  # and as the installed script hands over once to the checked script of a newer release.
  # rpm, dnf, uname, sudo and id are stand-ins that log (rpm names a missing package on stdout, as the real one does); curl reads the release from files.
  # The release holds a sub-package the script has never heard of (extra), debug and source packages, and two Fedora versions.
  rekta-update-checks-before-dnf =
    pkgs.runCommand "rekta-shell-rekta-update-checks-before-dnf"
      {
        nativeBuildInputs = [
          pkgs.curl
          pkgs.gawk
          pkgs.util-linux
        ];
      }
      ''
        # Nix gives a build a terminal; a pipe in its place sends the sentences to standard error, where the tests read them.
        exec > >(cat)
        update=${../packaging/fedora/rekta-update}
        mkdir bin hang logcurl tmp release && cd release
        for n in 44 45; do
          printf quickshell$n > quickshell-0.3.2-1.rekta.qt612.fc$n.x86_64.rpm
          printf qsdebug$n > quickshell-debuginfo-0.3.2-1.rekta.qt612.fc$n.x86_64.rpm
          printf qssource$n > quickshell-0.3.2-1.rekta.qt612.fc$n.src.rpm
          printf shell$n > rekta-shell-1.0-1.fc$n.x86_64.rpm
          printf backgrounds$n > rekta-shell-backgrounds-1.0-1.fc$n.noarch.rpm
          printf fonts$n > rekta-shell-fonts-1.0-1.fc$n.noarch.rpm
          printf extra$n > rekta-shell-extra-1.0-1.fc$n.noarch.rpm
          printf tiling$n > rekta-shell-tiling-krohnkite-1.0-1.fc$n.noarch.rpm
          printf debuginfo$n > rekta-shell-debuginfo-1.0-1.fc$n.x86_64.rpm
          printf debugsource$n > rekta-shell-debugsource-1.0-1.fc$n.x86_64.rpm
          printf source$n > rekta-shell-1.0-1.fc$n.src.rpm
        done
        printf update > rekta-update
        sha256sum * > SHA256SUMS
        { printf '{"tag_name":"v1.0","assets":['; for f in *; do printf '{"browser_download_url":"file://%s/%s"},' "$PWD" "$f"; done; printf '{}]}'; } > ../api.json
        cd ..
        cp -r release pristine
        pkgs45="quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm rekta-shell-1.0-1.fc45.x86_64.rpm rekta-shell-backgrounds-1.0-1.fc45.noarch.rpm rekta-shell-extra-1.0-1.fc45.noarch.rpm rekta-shell-fonts-1.0-1.fc45.noarch.rpm"
        pkgs44=$(echo "$pkgs45" | sed s/fc45/fc44/g)
        cat > bin/rpm <<'STUB'
        #!/bin/sh
        case "$*" in
        "-E %fedora") echo "''${FAKE_FEDORA:-45}" ;;
        -qf*) for last; do :; done
          if [ "$last" = "''${FAKE_OWNED:-}" ]; then echo rekta-shell; else echo "file $last is not owned by any package"; exit 1; fi ;;
        -qa*) echo "nothing changes" ;;
        -q*) for last; do :; done
          case $last in
          rekta-shell-extra) have=''${FAKE_INSTALLED_EXTRA:-''${FAKE_INSTALLED:-}} ;;
          rekta-shell-tiling-krohnkite) have=''${FAKE_INSTALLED_TILING:-} ;;
          quickshell) have=''${FAKE_INSTALLED_QS:-''${FAKE_INSTALLED:+0.3.2-1.rekta.qt612.fc45}} ;;
          *) have=''${FAKE_INSTALLED:-} ;;
          esac
          [ "$have" != none ] || have=
          [ -n "$have" ] || { echo "package $last is not installed"; exit 1; }
          # like the real one, a release names its Fedora
          case $have in *.fc*) ;; *) have=$have.fc''${FAKE_FEDORA:-45} ;; esac
          printf '%s' "$have" ;;
        --eval*) set -- $(echo "$2" | sed "s/.*vercmp('\([^']*\)', '\([^']*\)').*/\1 \2/")
          case $2 in [a-z]*) echo 1; exit ;; esac # rpm ranks a word below any number
          if [ "$1" = "$2" ]; then echo 0; elif [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n1)" = "$1" ]; then echo -1; else echo 1; fi ;;
        esac
        STUB
        printf '#!/bin/sh\necho "''${FAKE_ARCH:-x86_64}"\n' > bin/uname
        cat > bin/dnf <<'STUB'
        #!/bin/sh
        # like the real one, dnf speaks English only under LC_ALL=C and downgrades dependencies unless told not to
        refuse() {
          if [ "''${LC_ALL:-}" = C ]; then echo "Failed to resolve the transaction:"; else echo "(the same sentence in the system language)"; fi >&2
          exit 1
        }
        echo "''${SUDO:+sudo }dnf $*" >> "$DNF_LOG"
        for a; do case $a in /*) test -f "$a" || exit 1 ;; esac; done
        case "''${FAKE_DNF:-ok}:$*" in
        ok:*) ;;
        downgrade:*) case "$*" in
          *--setopt=allow_downgrade=False*) refuse ;;
          *) echo "Downgrading: kwin-libs" ;;
          esac ;;
        unsolvable:*) refuse ;;
        *) echo "Operation aborted by the user." >&2; exit 1 ;;
        esac
        STUB
        printf '#!/bin/sh\n[ "$1" != -n ] || shift\nexec env SUDO=1 "$@"\n' > bin/sudo
        printf '#!/bin/sh\necho "''${FAKE_UID:-1000}"\n' > bin/id
        cat > hang/curl <<'STUB'
        #!/bin/sh
        echo "$*" >> "$CURL_LOG"
        [ -z "''${FAIL_LIST:-}" ] || exit 28
        case "$*" in *.rpm*) exit 28 ;; esac
        exec ${pkgs.curl}/bin/curl "$@"
        STUB
        printf '#!/bin/sh\necho "$*" >> "$CURL_LOG"\nexec ${pkgs.curl}/bin/curl "$@"\n' > logcurl/curl
        chmod +x bin/* hang/* logcurl/*
        export SHELL=/bin/sh PATH=$PWD/bin:$PATH DNF_LOG=$PWD/dnf.log CURL_LOG=$PWD/curl.log REKTA_UPDATE_API=file://$PWD/api.json
        : > dnf.log
        no_downgrade=--setopt=allow_downgrade=False
        # what dnf was last called with, without the directories
        dnf_calls() { sed 's|/[^ ]*/||g' dnf.log; }

        # dnf gets every local RPM of this Fedora version, through sudo, with -y exactly when asked
        sh $update --yes
        dnf_calls > got
        cat > want <<WANT
        sudo dnf -y $no_downgrade --refresh install $pkgs45
        WANT
        diff want got
        : > dnf.log
        script -qec "sh $update" /dev/null < /dev/null
        dnf_calls | grep -Fx "sudo dnf $no_downgrade --refresh install $pkgs45"
        : > dnf.log
        FAKE_UID=0 sh $update --yes
        dnf_calls | grep -Fx "dnf -y $no_downgrade --refresh install $pkgs45"

        # on Fedora 44 the same release gives the fc44 files and nothing of fc45
        : > dnf.log
        FAKE_FEDORA=44 sh $update --yes
        dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh install $pkgs44"
        if dnf_calls | grep -F "fc45"; then exit 1; fi

        : > dnf.log
        FAKE_INSTALLED=1.0-1 sh $update --yes | grep -x result=current
        test ! -s dnf.log

        # an installed older version is updated with install, every file, no "up to date"
        FAKE_INSTALLED=0.9-1 sh $update --yes > out.log
        if grep result=current out.log; then exit 1; fi
        dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh install $pkgs45"
        # one older sub-package is enough to update, and one that is not installed yet comes with the update
        for extra in 0.9-1 none; do
          : > dnf.log
          FAKE_INSTALLED=1.0-1 FAKE_INSTALLED_EXTRA=$extra sh $update --yes > out.log
          if grep result=current out.log; then exit 1; fi
          dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh install $pkgs45"
        done
        # A rekta-update installed before this package existed takes every sub-package whose name is one word: this one has two,
        # so no update switches tiling on.
        tiling=$(sed -n "s/^%package \(tiling.*\)/rekta-shell-\1/p" ${../packaging/fedora/rekta-shell.spec})
        test "$tiling" = rekta-shell-tiling-krohnkite
        if echo "$tiling-1.0-1.fc45.noarch.rpm" | grep -E "^rekta-shell(-[a-z][a-z0-9]*)?-[0-9]"; then exit 1; fi
        # The packages rekta-update lets somebody remove are exactly those of the spec that rekta-shell does not require.
        for sub in $(sed -n "s/^%package //p" ${../packaging/fedora/rekta-shell.spec}); do
          grep -qE "^Requires: +%\{name\}-$sub " ${../packaging/fedora/rekta-shell.spec} || echo "rekta-shell-$sub"
        done | paste -sd' ' > optional
        sed -n "s/^optional='\(.*\)'$/\1/p" $update | diff optional -
        # the package that switches tiling on comes only when asked for, and from then on with every update
        : > dnf.log
        sh $update --yes --tiling
        dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh install $pkgs45 rekta-shell-tiling-krohnkite-1.0-1.fc45.noarch.rpm"
        : > dnf.log
        FAKE_INSTALLED=1.0-1 sh $update --yes --tiling
        dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh install $pkgs45 rekta-shell-tiling-krohnkite-1.0-1.fc45.noarch.rpm"
        : > dnf.log
        FAKE_INSTALLED=0.9-1 FAKE_INSTALLED_TILING=0.9-1 sh $update --yes
        dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh install $pkgs45 rekta-shell-tiling-krohnkite-1.0-1.fc45.noarch.rpm"
        # --force installs the same version again with reinstall
        : > dnf.log
        FAKE_INSTALLED=1.0-1 sh $update --yes --force
        dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh reinstall $pkgs45"
        : > dnf.log
        # an installed version newer than the release is left alone, also with --force
        for args in --yes "--yes --force"; do
          FAKE_INSTALLED=2.0-1 sh $update $args > out.log 2> error.log
          test "$(tr -s ' \n' ' ' < error.log)" = "done Your rekta-shell 2.0-1.fc45 is newer than version 1.0. Nothing was changed. "
          grep -x result=newer out.log
          if grep result=current out.log; then exit 1; fi
          test ! -s dnf.log
        done
        # a newer sub-package stops the update as well, whatever the other packages are
        for main in 1.0-1 0.9-1; do
          FAKE_INSTALLED=$main FAKE_INSTALLED_EXTRA=2.0-1 sh $update --yes > out.log 2> error.log
          tr -s ' \n' ' ' < error.log | grep -F "Your rekta-shell-extra 2.0-1.fc45 is newer than version 1.0."
          test ! -s dnf.log
        done

        # an older Quickshell (Fedora's 0.2, a build of the same version from elsewhere, or ours built against an older Qt) is replaced with the release's; one that is not installed comes along
        for qs in 0.2.1^git20260209.dacfa9d-6.fc45 0.3.2-1.fc45 0.3.2-1.rekta.qt611.fc45 none; do
          : > dnf.log
          FAKE_INSTALLED=1.0-1 FAKE_INSTALLED_QS=$qs sh $update --yes > out.log
          if grep result=current out.log; then exit 1; fi
          dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh install $pkgs45"
        done
        # a newer Quickshell is kept with one sentence while the older rekta-shell is installed without it
        pkgs45_without_qs=''${pkgs45#quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm }
        : > dnf.log
        FAKE_INSTALLED=0.9-1 FAKE_INSTALLED_QS=0.3.3-1.fc45 sh $update --yes > out.log 2> error.log
        tr -s ' \n' ' ' < error.log | grep -F "Your quickshell 0.3.3-1.fc45 is newer than the one in this version. I'll leave it as it is."
        grep -x result=installed out.log
        dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh install $pkgs45_without_qs"
        # a kept Quickshell alone does not make an update due
        : > dnf.log
        FAKE_INSTALLED=1.0-1 FAKE_INSTALLED_QS=0.3.3-1.fc45 sh $update --yes | grep -x result=current
        test ! -s dnf.log
        : > dnf.log
        # on a system with nothing of the release and no Qt at all, the one dnf call is all there is: no question about KWin or Qt before it
        sh $update --yes
        test "$(wc -l < dnf.log)" -eq 1

        # when dnf refuses, its solver is asked once more without changing anything, and the sentence names the cause only if it was the solver
        : > dnf.log
        # a system whose KWin or Qt is newer than the release's is such a refusal: nothing is downgraded, also with --yes
        for dnf in unsolvable downgrade; do
          : > dnf.log
          if FAKE_DNF=$dnf sh $update --yes > out.log 2> error.log; then exit 1; fi
          if grep "Downgrading" out.log error.log; then exit 1; fi
          grep -Fx "waiting  This version doesn't fit your Fedora yet." error.log
          grep -Fx "Nothing was changed." error.log
          grep -x result=refused out.log
          test "$(dnf_calls)" = "sudo dnf -y $no_downgrade --refresh install $pkgs45
        sudo dnf $no_downgrade --assumeno install $pkgs45"
        done
        : > dnf.log
        if FAKE_DNF=declined sh $update --yes > out.log 2> error.log; then exit 1; fi
        grep -F "Nothing was installed. The reason is above." error.log
        grep -x result=failed out.log
        : > dnf.log

        # every download goes through the one guarded curl call, with all its flags; the other Fedora's, source and debug files stay on the server
        : > curl.log
        PATH=$PWD/logcurl:$PATH sh $update --yes
        test "$(wc -l < curl.log)" -eq 2
        test "$(grep -o "[^/ ]*\.rpm " curl.log | sort -u | wc -l)" -eq 5
        for flag in --fail --connect-timeout --speed-limit --speed-time "--proto =file,https --proto-redir =https"; do
          if grep -vF -e "$flag" curl.log; then exit 1; fi
        done
        if grep -E 'fc44|src\.rpm|debug|/rekta-update$' curl.log; then exit 1; fi
        : > dnf.log

        # a Fedora version the release has no RPMs for ends with one sentence and exit 1, before any RPM is downloaded
        stops() {
          : > curl.log
          status=0
          PATH=$PWD/logcurl:$PATH sh $update --yes 2> error.log || status=$?
          test "$status" -eq 1
          test "$(tr -s ' \n' ' ' < error.log)" = "failed $1 Nothing was changed. "
          test "$(wc -l < curl.log)" -eq 1
          if grep -F .rpm curl.log; then exit 1; fi
          test ! -s dnf.log
        }
        FAKE_FEDORA=43 stops "I can only find version 1.0 for Fedora 44 and 45, not for your Fedora 43."
        FAKE_ARCH=aarch64 stops "I can't find version 1.0 for your Fedora 45 on aarch64."
        # the built versions come from the file names: sorted, each once, source and sub-packages not counted
        rel() { printf '{"tag_name":"v1.0","assets":['; for f; do printf '{"browser_download_url":"file:///x/%s"},' "$f"; done; printf '{}]}'; }
        rel rekta-shell-1.0-1.fc46.x86_64.rpm rekta-shell-1.0-1.fc44.x86_64.rpm rekta-shell-1.0-1.fc45.x86_64.rpm rekta-shell-1.0-1.fc45.src.rpm rekta-shell-1.0-1.fc45.aarch64.rpm rekta-shell-1.0-1.fc47.src.rpm rekta-shell-backgrounds-1.0-1.fc43.noarch.rpm > api3.json
        FAKE_FEDORA=43 REKTA_UPDATE_API=file://$PWD/api3.json stops "I can only find version 1.0 for Fedora 44, 45 and 46, not for your Fedora 43."
        rel rekta-shell-1.0-1.fc45.x86_64.rpm > api1.json
        FAKE_FEDORA=44 REKTA_UPDATE_API=file://$PWD/api1.json stops "I can only find version 1.0 for Fedora 45, not for your Fedora 44."
        rel SHA256SUMS rekta-update > api0.json
        REKTA_UPDATE_API=file://$PWD/api0.json stops "I can't find any packages for Fedora in version 1.0."

        # every downloaded file has its own tampered and its own missing-entry case, the unknown sub-package's too
        refuses() {
          : > dnf.log
          if TMPDIR=$PWD/tmp sh $update --yes 2> error.log; then exit 1; fi
          grep -F "$1" error.log
          test ! -s dnf.log
          test -z "$(ls -A tmp)"
          cp pristine/* release/
        }
        for f in quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm rekta-shell-1.0-1.fc45.x86_64.rpm rekta-shell-backgrounds-1.0-1.fc45.noarch.rpm rekta-shell-fonts-1.0-1.fc45.noarch.rpm rekta-shell-extra-1.0-1.fc45.noarch.rpm; do
          printf tampered >> release/$f
          refuses "A package didn't arrive the way it was published."
        done
        for word in quickshell-0.3.2-1.rekta.qt612.fc45 rekta-shell-1.0-1.fc45 backgrounds-1.0-1.fc45 fonts-1.0-1.fc45 extra-1.0-1.fc45; do
          grep -v "$word" pristine/SHA256SUMS > release/SHA256SUMS
          refuses "A checksum is missing or not clear"
        done
        cat pristine/SHA256SUMS pristine/SHA256SUMS > release/SHA256SUMS
        refuses "A checksum is missing or not clear"

        # a stalled or limited server ends with a message, curl is told to give up and to stay on https
        : > curl.log
        if FAIL_LIST=1 PATH=$PWD/hang:$PATH REKTA_UPDATE_API=https://api.invalid/releases sh $update --yes 2> error.log; then exit 1; fi
        grep "I can't reach github.com" error.log
        for flag in --fail --connect-timeout --speed-limit --speed-time "--proto =https --proto-redir =https"; do
          grep -F -e "$flag" curl.log
        done
        if PATH=$PWD/hang:$PATH sh $update --yes 2> error.log; then exit 1; fi
        grep "I can't reach github.com" error.log
        grep -F -e "--proto =file,https --proto-redir =https" curl.log

        # The installed script of an older package runs the release's own script in its place: once, with the same arguments and its exit status.
        installed=$PWD/installed-rekta-update
        cp $update $installed
        printf '#!/bin/sh\nprintf "<%%s>" "$@" >> "%s"\nexit 7\n' $PWD/renewed.log > new-script
        # <tag> <file for the release's script>: an API answer over the release with that script in it, listed in SHA256SUMS
        renewing_release() {
          cp pristine/* release/
          cp "$2" release/rekta-update
          (cd release && rm SHA256SUMS && sha256sum * > SHA256SUMS)
          sed "s/\"tag_name\":\"v1.0\"/\"tag_name\":\"$1\"/" api.json > api-renew.json
        }
        # <installed version> <arguments...>: runs the installed script; sets status
        run_installed() {
          version=$1; shift
          : > dnf.log; : > curl.log; : > renewed.log
          status=0
          FAKE_OWNED=$installed FAKE_INSTALLED=$version TMPDIR=$PWD/tmp PATH=$PWD/logcurl:$PATH REKTA_UPDATE_API=file://$PWD/api-renew.json \
            timeout 60 sh $installed "$@" > out.log 2> error.log || status=$?
          test -z "$(ls -A tmp)"
          cmp $update $installed
        }
        fetched_scripts() { grep -c '/rekta-update$' curl.log || true; }
        renewing_release v1.0 new-script
        run_installed 0.9-1 --yes --force
        test "$status" -eq 7
        test "$(cat renewed.log)" = "<--yes><--force>"
        test ! -s out.log
        test ! -s dnf.log
        # it does so before it judges the release or downloads an RPM: what the release holds, and for which Fedora, is for the newer script to say
        test "$(sed 's|.*/||' curl.log)" = "api-renew.json
        SHA256SUMS
        rekta-update"
        FAKE_FEDORA=43 run_installed 0.9-1 --yes
        test "$status" -eq 7
        # the real script as the release's hands over no further and does the update
        renewing_release v1.0 $update
        run_installed 0.9-1 --yes
        test "$status" -eq 0
        test "$(fetched_scripts)" -eq 1
        test "$(dnf_calls)" = "sudo dnf -y $no_downgrade --refresh install $pkgs45"

        # a session release is compared in the package's spelling; the same or an older release hands over nothing
        newer=v0.1.5+20261224.0100.0a1b2c3
        renewing_release $newer new-script
        for have in 0.1.4 0.1.5 0.1.5^20261222.1433git082e33a; do
          run_installed $have-1 --yes
          test "$status" -eq 7
        done
        for have in 0.1.5^20261224.0100git0a1b2c3 0.1.5^20261225.0100git082e33a 0.1.6; do
          run_installed $have-1 --yes
          test ! -s renewed.log
          test "$(fetched_scripts)" -eq 0
        done
        # a tag that is no plain version never reaches rpm, which would evaluate it
        renewing_release 'v9%(touch evaluated)' new-script
        run_installed 0.9-1 --yes
        test ! -s renewed.log
        test ! -e evaluated
        # root never runs a downloaded script, and a script that is not the package's stays itself
        renewing_release v1.0 new-script
        FAKE_UID=0 run_installed 0.9-1 --yes
        test ! -s renewed.log
        dnf_calls | grep -Fx "dnf -y $no_downgrade --refresh install $pkgs45"
        cp $update copy
        FAKE_INSTALLED=0.9-1 REKTA_UPDATE_API=file://$PWD/api-renew.json sh copy --yes
        test ! -s renewed.log

        # a wrong checksum stops with one sentence before a line of the script runs; two checksums for it do the same
        printf tampered >> release/rekta-update
        run_installed 0.9-1 --yes
        test "$status" -eq 1
        grep -Fx "failed  A package didn't arrive the way it was published." error.log
        grep -Fx "  rekta-update" error.log
        test ! -s renewed.log
        test ! -s dnf.log
        renewing_release v1.0 new-script
        grep ' rekta-update$' pristine/SHA256SUMS >> release/SHA256SUMS
        run_installed 0.9-1 --yes
        test "$status" -eq 1
        test ! -s renewed.log
        test ! -s dnf.log
        # a release without the script, or without a checksum for it, is installed by the script at hand
        renewing_release v1.0 new-script
        sed -i '/ rekta-update$/d' release/SHA256SUMS
        run_installed 0.9-1 --yes
        test "$status" -eq 0
        test ! -s renewed.log
        dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh install $pkgs45"
        renewing_release v1.0 new-script
        sed -i 's|{"browser_download_url":"[^"]*/rekta-update"},||' api-renew.json
        if grep '/rekta-update"' api-renew.json; then exit 1; fi
        run_installed 0.9-1 --yes
        test "$status" -eq 0
        dnf_calls | grep -Fx "sudo dnf -y $no_downgrade --refresh install $pkgs45"
        cp pristine/* release/

        # only https and file lists are accepted
        : > curl.log
        if REKTA_UPDATE_API=http://example.invalid/releases sh $update --yes 2> error.log; then exit 1; fi
        grep "accepts only https:// and file://" error.log
        test ! -s curl.log
        sh $update --help | grep "REKTA_UPDATE_API is for tests only"
        touch $out
      '';

  # The install test replaces Fedora's Quickshell with the build's, installing every binary package of the build,
  # Quickshell and rekta-shell with its sub-packages, and none of its source or debug packages. It then insists that Quickshell
  # is ours, runs, was built for the Qt of the system (named in its release and in its private-API requirements) and
  # comes from no COPR. rpm, dnf and quickshell are stand-ins that log and answer per call; the script runs up to its
  # first question about rekta-shell, which the stand-in refuses, so reaching that call means every Quickshell check passed.
  ci-install-test-installs-every-package =
    pkgs.runCommand "rekta-shell-ci-install-test-installs-every-package" { }
      ''
        script=${../packaging/fedora/ci-install-test.sh}
        mkdir bin rpms
        for f in quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm quickshell-0.3.2-1.rekta.qt612.fc45.src.rpm quickshell-debuginfo-0.3.2-1.rekta.qt612.fc45.x86_64.rpm \
          quickshell-debugsource-0.3.2-1.rekta.qt612.fc45.x86_64.rpm rekta-shell-1.0-1.fc45.x86_64.rpm rekta-shell-backgrounds-1.0-1.fc45.noarch.rpm \
          rekta-shell-extra-1.0-1.fc45.noarch.rpm rekta-shell-plymouth-1.0-1.fc45.noarch.rpm rekta-shell-1.0-1.fc45.src.rpm \
          rekta-shell-debuginfo-1.0-1.fc45.x86_64.rpm rekta-shell-debugsource-1.0-1.fc45.x86_64.rpm; do touch rpms/$f; done
        cat > bin/rpm <<'STUB'
        #!/bin/sh
        echo "rpm $*" >> "$CALLS"
        case "$*" in
        *'--requires quickshell') cat "$FAKE_REQUIRES" ;;
        *'--requires rekta-shell') exit 1 ;;
        *'%{release}'*quickshell) echo "0.3.2-1.rekta.qt''${FAKE_QT_TAG-612}.fc45" ;;
        *'%{release}'*rekta-shell) echo "''${FAKE_SHELL_RELEASE-1.qt''${FAKE_QT_TAG-612}.kwin6.8.5.fc45}" ;;
        *'%{version}'*kwin-libs) printf '%s' 6.8.5 ;;
        *'--qf'*quickshell) echo "''${FAKE_FEDORA_QS:-0.2.1}" ;;
        *'%{version}'*qt6-qtbase) printf '%s' "''${FAKE_QT:-6.12.1}" ;;
        esac
        STUB
        cat > bin/dnf <<'STUB'
        #!/bin/sh
        echo "dnf $*" >> "$CALLS"
        case "$*" in *repolist*) cat "$FAKE_REPOS" ;; esac
        STUB
        cat > bin/plymouth-set-default-theme <<'STUB'
        #!/bin/sh
        echo "plymouth-set-default-theme $*" >> "$CALLS"
        echo spinner
        STUB
        cat > bin/quickshell <<'STUB'
        #!/bin/sh
        echo "''${FAKE_VERSION:-Quickshell 0.3.2 (revision r, distributed by d)}"
        STUB
        chmod +x bin/*
        export PATH=$PWD/bin:$PATH CALLS=$PWD/calls.log
        printf 'libQt6Gui.so.6(Qt_6.12_PRIVATE_API)(64bit)\nlibQt6Qml.so.6(Qt_6.12_PRIVATE_API)(64bit)\nlibc.so.6()(64bit)\n' > req.ok
        printf 'libQt6Gui.so.6(Qt_6.11_PRIVATE_API)(64bit)\nlibc.so.6()(64bit)\n' > req.old
        printf 'libQt6Gui.so.6(Qt_6.12_PRIVATE_API)(64bit)\nlibQt6Qml.so.6(Qt_6.11_PRIVATE_API)(64bit)\n' > req.mixed
        printf 'libc.so.6()(64bit)\n' > req.none
        printf 'libQt6Gui.so.6(Qt_6.13_PRIVATE_API)(64bit)\n' > req.new
        printf 'fedora\nupdates\n' > repos.ok
        printf 'fedora\ncopr:copr.fedorainfracloud.org:someone:quickshell\nupdates\n' > repos.copr
        export FAKE_REQUIRES=$PWD/req.ok FAKE_REPOS=$PWD/repos.ok

        run() {
          : > calls.log
          if sh $script rpms 2> error.log; then echo "the install test ended without asking about rekta-shell" >&2; exit 1; fi
        }
        reached() { grep -F -e '--requires rekta-shell' calls.log > /dev/null; }

        # Fedora's Quickshell is installed and checked to be 0.2 first, then the build goes in over it, all in one call
        run
        test "$(sed -n '1,2p' calls.log)" = "dnf -y install quickshell
        rpm -q --qf %{version}\n quickshell"
        grep -Fx "dnf -y --refresh install rpms/quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm rpms/rekta-shell-1.0-1.fc45.x86_64.rpm rpms/rekta-shell-backgrounds-1.0-1.fc45.noarch.rpm rpms/rekta-shell-extra-1.0-1.fc45.noarch.rpm rpms/rekta-shell-plymouth-1.0-1.fc45.noarch.rpm" calls.log
        # The system's boot splash theme is read before the install, which comes after it
        test "$(sed -n 3p calls.log)" = "dnf -y install plymouth-scripts"
        test "$(sed -n 4p calls.log | cut -d' ' -f1)" = plymouth-set-default-theme
        test "$(sed -n 5p calls.log | cut -d' ' -f1-3)" = "dnf -y --refresh"
        # every Quickshell check passes on a Quickshell that is ours, for this Qt, without a COPR, on another Qt as well
        reached
        FAKE_QT=6.13.0 FAKE_QT_TAG=613 FAKE_REQUIRES=$PWD/req.new run
        reached

        # each check fails the test before it reaches rekta-shell: a Quickshell for another Qt (in its requirements, in one of
        # them, in none, or only in its release), a wrong version, a COPR
        refused() { run; if reached; then echo "reached rekta-shell although $1" >&2; exit 1; fi; }
        FAKE_REQUIRES=$PWD/req.old refused "its requirements name Qt 6.11 on Qt 6.12"
        FAKE_REQUIRES=$PWD/req.mixed refused "one requirement names Qt 6.11"
        FAKE_REQUIRES=$PWD/req.none refused "it names no Qt"
        FAKE_QT_TAG=611 refused "its release names Qt 6.11 on Qt 6.12"
        FAKE_QT_TAG= refused "its release names no Qt"
        FAKE_VERSION="Quickshell 0.2.1" refused "it prints another version"
        FAKE_REPOS=$PWD/repos.copr refused "a COPR is listed"
        FAKE_SHELL_RELEASE=1.fc45 refused "the shell names no Qt and no KWin"
        FAKE_SHELL_RELEASE=1.qt612.kwin6.8.4.fc45 refused "the shell names another KWin"
        FAKE_SHELL_RELEASE=1.qt611.kwin6.8.5.fc45 refused "the shell names another Qt"

        # a Fedora whose Quickshell is not 0.2 has nothing to replace: the test stops before installing and says so
        FAKE_FEDORA_QS=0.3.2 run
        if grep -F -e "--refresh" calls.log; then exit 1; fi
        test "$(cat error.log)" = "Fedora now ships quickshell 0.3.2 (0.3 or newer), so there is nothing to replace; the replace-0.2 step of this test no longer applies and must be adapted."
        touch $out
      '';

  # The COPR step builds the release's newest SRPM of Quickshell and then of rekta-shell, and stops after a failed
  # build. Without credentials it succeeds without calling dnf or copr-cli; with an ended token it stops before
  # installing anything. dnf and copr-cli are stand-ins that log each call; copr-cli also logs the mode of the
  # configuration file it finds. The secrets are made-up words that must never reach the output.
  ci-copr-builds-quickshell-before-rekta-shell =
    pkgs.runCommand "rekta-shell-ci-copr-builds-quickshell-before-rekta-shell" { }
      ''
        script=${../packaging/fedora/ci-copr.sh}
        workflow=${../.github/workflows/rpm.yml}
        mkdir bin srpms srpms-without-quickshell
        for f in quickshell-0.3.2-1.rekta.qt611.fc44.src.rpm quickshell-0.3.2-1.rekta.qt612.fc45.src.rpm rekta-shell-1.0-1.fc44.src.rpm \
          rekta-shell-1.0-1.fc45.src.rpm quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm rekta-shell-1.0-1.fc45.x86_64.rpm; do touch srpms/$f; done
        touch srpms-without-quickshell/rekta-shell-1.0-1.fc45.src.rpm
        cat > bin/dnf <<'STUB'
        #!/bin/sh
        echo "dnf $*" >> "$CALLS"
        STUB
        cat > bin/copr-cli <<'STUB'
        #!/bin/sh
        echo "copr-cli $*" >> "$CALLS"
        echo "config mode $(stat -c %a "$HOME/.config/copr")" >> "$CALLS"
        if [ -n "$FAKE_INTERRUPT" ]; then case "$*" in *"$FAKE_INTERRUPT"*) kill -''${FAKE_SIGNAL:-INT} $PPID ;; esac; fi
        if [ -n "$FAKE_FAIL" ]; then
          case "$*" in *"$FAKE_FAIL"*) echo "build failed" >&2; exit 4 ;; esac
        fi
        STUB
        chmod +x bin/*
        export PATH=$PWD/bin:$PATH CALLS=$PWD/calls.log
        umask 022
        today=$(date -u +%F)
        days() { date -u -d "$1 days" +%F; }

        # Overrides come as NAME=value arguments of env, after the defaults.
        dir=srpms
        run() {
          rm -rf home calls.log
          mkdir home
          : > calls.log
          status=0
          env HOME=$PWD/home FAKE_FAIL= FAKE_INTERRUPT= COPR_LOGIN=login-secret-L1 COPR_TOKEN=token-secret-T1 COPR_USERNAME=example-owner \
            COPR_TOKEN_EXPIRES=$(days 100) "$@" sh $script build $dir fedora-44-x86_64 fedora-45-x86_64 > out.log 2>&1 || status=$?
          # no word of the credentials is printed, on any path
          if grep -F -e login-secret-L1 -e token-secret-T1 out.log; then echo "a credential reached the output" >&2; exit 1; fi
          return "$status"
        }
        builds() { grep -c '^copr-cli build' calls.log || true; }
        refused() { if run "$@"; then echo "ci-copr.sh succeeded with: $*" >&2; exit 1; fi; }
        calls_nothing() { test ! -s calls.log; test ! -e home/.config; }

        # without credentials, the empty ones a fork gets, it says so and does nothing
        run COPR_LOGIN= COPR_TOKEN=
        grep -Fx '::notice::COPR build skipped: no credentials (COPR_LOGIN, COPR_TOKEN) in this repository' out.log
        calls_nothing
        run COPR_TOKEN=
        grep -F '::notice::COPR build skipped' out.log
        calls_nothing

        # with credentials: Quickshell, then rekta-shell, each the SRPM of the newest Fedora, for every chroot
        run
        test "$(wc -l < calls.log)" = 5
        test "$(sed -n 1p calls.log)" = "dnf -y install copr-cli"
        test "$(sed -n 2p calls.log)" = "copr-cli build --chroot fedora-44-x86_64 --chroot fedora-45-x86_64 example-owner/rekta-shell srpms/quickshell-0.3.2-1.rekta.qt612.fc45.src.rpm"
        test "$(sed -n 4p calls.log)" = "copr-cli build --chroot fedora-44-x86_64 --chroot fedora-45-x86_64 example-owner/rekta-shell srpms/rekta-shell-1.0-1.fc45.src.rpm"
        # the configuration file is the owner's alone, whatever the umask, and holds what copr-cli reads
        test "$(sed -n 3p calls.log)" = "config mode 600"
        test "$(sed -n 5p calls.log)" = "config mode 600"
        test "$(sed -n 1p home/.config/copr)" = "[copr-cli]"
        grep -Fx 'username = example-owner' home/.config/copr
        grep -Fx 'login = login-secret-L1' home/.config/copr
        grep -Fx 'token = token-secret-T1' home/.config/copr
        grep -Fx 'copr_url = https://copr.fedorainfracloud.org' home/.config/copr
        # no word of the credentials is printed
        if grep -F -e login-secret-L1 -e token-secret-T1 out.log calls.log; then exit 1; fi
        # one chroot gives one option
        rm -rf home calls.log
        mkdir home
        env HOME=$PWD/home FAKE_FAIL= COPR_LOGIN=a COPR_TOKEN=b COPR_USERNAME=example-owner COPR_TOKEN_EXPIRES=$(days 100) \
          sh $script build srpms fedora-45-x86_64 > /dev/null
        grep -Fx "copr-cli build --chroot fedora-45-x86_64 example-owner/rekta-shell srpms/rekta-shell-1.0-1.fc45.src.rpm" calls.log

        # a failed Quickshell build, which copr-cli reports by its exit status, stops before rekta-shell is built
        refused FAKE_FAIL=srpms/quickshell
        test "$(builds)" = 1
        if grep -F rekta-shell-1.0 calls.log; then exit 1; fi
        refused FAKE_FAIL=srpms/rekta-shell
        test "$(builds)" = 2

        # an interrupt that copr-cli survives with status 0 still ends the job before rekta-shell is built
        refused FAKE_INTERRUPT=srpms/quickshell
        test "$(builds)" = 1
        if grep -F rekta-shell-1.0 calls.log; then exit 1; fi
        grep -F "::error::interrupted" out.log
        # the same with TERM
        refused FAKE_INTERRUPT=srpms/quickshell FAKE_SIGNAL=TERM
        test "$(builds)" = 1
        grep -F "::error::interrupted" out.log

        # a token that has run out stops before anything is installed; thirty days or fewer before its end it warns
        refused COPR_TOKEN_EXPIRES="$(days -1)"
        grep -F "::error::the COPR token ran out on" out.log
        calls_nothing
        run COPR_TOKEN_EXPIRES="$today"
        grep -F "::warning::the COPR token runs out in 0 days" out.log
        run COPR_TOKEN_EXPIRES="$(days 30)"
        grep -F "::warning::the COPR token runs out in 30 days" out.log
        run COPR_TOKEN_EXPIRES="$(days 31)"
        if grep -F "::warning" out.log; then exit 1; fi
        # it needs a date, an owner and a Quickshell SRPM, and says what is missing before it installs anything
        refused COPR_TOKEN_EXPIRES=
        grep -F "::error::COPR_TOKEN_EXPIRES must be" out.log
        calls_nothing
        refused COPR_TOKEN_EXPIRES=2026-02-31
        grep -F "::error::COPR_TOKEN_EXPIRES is not a date" out.log
        calls_nothing
        refused COPR_USERNAME=
        grep -F "::error::COPR_USERNAME is not set" out.log
        calls_nothing
        dir=srpms-without-quickshell
        refused
        grep -F "::error::no quickshell SRPM in srpms-without-quickshell" out.log
        calls_nothing
        if sh $script build srpms > /dev/null 2>&1; then echo "ci-copr.sh ran without a chroot" >&2; exit 1; fi

        # the job runs after the release or its rebuild, one at a time, for the Fedoras of the matrix, and only its step gets the secrets
        copr=$(sed -n '/^  copr:/,/^  # Until here/p' $workflow)
        for line in "!cancelled() && (needs.release.result == 'success' || needs.republish.outputs.published == 'true')" "needs: [releases, release, republish]" "timeout-minutes: 120" "group: copr" \
          "cancel-in-progress: false" "join(fromJSON(needs.releases.outputs.fedora), ' ')" 'for n in $FEDORA; do set -- "$@" "fedora-$n-x86_64"; done' 'sh packaging/fedora/ci-copr.sh build rpms "$@"'; do
          printf '%s\n' "$copr" | grep -F -- "$line"
        done
        test "$(printf '%s\n' "$copr" | grep -c 'secrets\.')" = 2
        if printf '%s\n' "$copr" | sed -n '/- name: Build in COPR/q;p' | grep -F 'secrets.'; then exit 1; fi
        touch $out
      '';

  # The daily rebuild: it runs when Fedora offers another KWin patch or Qt minor than the newest release names, only warns
  # for another KWin series, puts only newer builds into the release, leaves it whole for rekta-update at every step, and
  # does nothing the second time. gh is a stand-in that keeps the release in a directory, docker one that answers for Fedora.
  ci-rebuild-replaces-what-fedora-left-behind =
    pkgs.runCommand "rekta-shell-ci-rebuild-replaces-what-fedora-left-behind" { }
      ''
        mkdir -p bin packaging remote built
        cp ${../packaging/fedora/ci-rebuild.sh} packaging/ci-rebuild.sh
        cp ${../packaging/fedora/ci-release-assets.sh} packaging/ci-release-assets.sh
        cat > bin/gh <<'STUB'
        #!/bin/sh
        echo "gh $*" >> "$CALLS"
        remote=''${REMOTE:?}
        change() {
          [ -n "$FAKE_DIE_AT" ] || return 0
          echo . >> "$CHANGES"
          [ "$(wc -l < "$CHANGES")" -ne "$FAKE_DIE_AT" ] || exit 1
        }
        case "$2" in
        create) echo "a second release" >&2; exit 1 ;;
        list) echo v1.0 ;;
        view)
          case "$*" in
          *starter*) cat "$STARTERS" ;;
          *) ls "$remote" ;;
          esac
          ;;
        download)
          if [ -s "$STARTERS" ]; then echo "an asset cannot be downloaded" >&2; exit 1; fi
          cp "$remote"/* "$5"
          ;;
        upload)
          shift 3
          clobber=
          for file; do [ "$file" != --clobber ] || clobber=1; done
          for file; do
            [ "$file" != --clobber ] || continue
            asset=''${file##*/}
            if [ -e "$remote/''${asset:?}" ]; then
              if [ -z "$clobber" ]; then echo "asset exists" >&2; exit 1; fi
              change || exit 1
              rm "''${remote:?}/''${asset:?}"
            fi
            change || exit 1
            cp "$file" "$remote/"
          done
          ;;
        delete-asset)
          asset=''${4:?}
          change || exit 1
          rm "''${remote:?}/''${asset:?}"
          sed -i "/^$asset\$/d" "$STARTERS"
          ;;
        esac
        STUB
        cat > bin/docker <<'STUB'
        #!/bin/sh
        echo "docker $*" >> "$CALLS"
        case "$*" in
        *fedora:44*) printf 'kwin-libs %s\nqt6-qtbase %s\n' "$KWIN44" "$QT" ;;
        *) printf 'kwin-libs 6.8.3\nkwin-libs %s\nqt6-qtbase %s\n' "$KWIN45" "$QT" ;;
        esac
        STUB
        chmod +x bin/*
        export PATH=$PWD/bin:$PATH CALLS=$PWD/calls.log REMOTE=$PWD/remote GITHUB_OUTPUT=$PWD/output CHANGES=$PWD/changes STARTERS=$PWD/starters FAKE_DIE_AT=
        : > starters

        # the RPMs of a build for one Fedora: rpms <dir> <fedora> <qt> <kwin>
        rpms() {
          for package in rekta-shell-1.0 rekta-shell-fonts-1.0; do touch "$1/$package-1.qt$3.kwin$4.fc$2.x86_64.rpm"; done
          echo "$2 $3" > "$1/quickshell-0.3.2-1.rekta.qt$3.fc$2.x86_64.rpm"
          touch "$1/rekta-shell-1.0-1.qt$3.kwin$4.fc$2.src.rpm" "$1/quickshell-0.3.2-1.rekta.qt$3.fc$2.src.rpm"
        }
        release() {
          rm -rf ./remote ./built
          mkdir remote built
          rpms built 44 612 6.8.5
          rpms built 45 612 6.8.5
          echo update > built/rekta-update
          sh packaging/ci-release-assets.sh built > assets 2> /dev/null
          while read -r name; do cp "built/$name" remote/; done < assets
          rm -rf ./built
          mkdir built
          export KWIN44=6.8.5 KWIN45=6.8.5 QT=6.12.1
        }
        stale() {
          : > output
          sh packaging/ci-rebuild.sh stale > stale.log
        }
        finish() { sh packaging/ci-rebuild.sh finish v1.0; }
        needs_rebuild() { stale; grep -Fx tag=v1.0 output; }
        needs_nothing() { stale; test ! -s output; }
        build() {
          rm -rf ./built
          mkdir built
          rpms built 44 "$1" "$KWIN44"
          rpms built 45 "$1" "$KWIN45"
        }
        publish() {
          : > output
          : > calls.log
          sh packaging/ci-rebuild.sh publish v1.0 built > publish.log
        }
        # what rekta-update relies on: one RPM of each package per Fedora, and SHA256SUMS over exactly the release's files
        whole() {
          (cd remote && sha256sum --check --quiet SHA256SUMS)
          test "$(cd remote && ls | grep -vx -e SHA256SUMS -e rebuild-unfinished | sort)" = "$(sed 's/^[0-9a-f]*  //' remote/SHA256SUMS | sort)"
          test -z "$(ls remote | grep -v src | sed 's/-[^-]*-[^-]*\.\(fc[0-9]*\)\./ \1./' | sort | uniq -d)"
          test "$(ls remote/*.src.rpm | wc -l)" = 2
        }

        release
        whole
        needs_nothing
        grep -Fx "nothing to rebuild for release v1.0" stale.log
        grep -F "registry.fedoraproject.org/fedora:44 dnf" calls.log
        grep -F "registry.fedoraproject.org/fedora:45 dnf" calls.log

        # a new KWin patch on one Fedora: its rekta-shell is replaced, the other Fedora's and Quickshell stay as they are
        export KWIN45=6.8.10
        needs_rebuild
        build 612
        echo rebuilt > built/quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm
        publish
        grep -Fx published=true output
        whole
        # until its COPR build is done the rebuild counts as unfinished
        needs_rebuild
        finish
        test -e remote/rekta-shell-1.0-1.qt612.kwin6.8.10.fc45.x86_64.rpm
        test -e remote/rekta-shell-fonts-1.0-1.qt612.kwin6.8.10.fc45.x86_64.rpm
        test -e remote/rekta-shell-1.0-1.qt612.kwin6.8.10.fc45.src.rpm
        test -e remote/rekta-shell-1.0-1.qt612.kwin6.8.5.fc44.x86_64.rpm
        test ! -e remote/rekta-shell-1.0-1.qt612.kwin6.8.5.fc45.x86_64.rpm
        test "$(cat remote/quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm)" = "45 612"
        # nothing is published twice
        needs_nothing
        publish
        test ! -s output
        grep -F "gave nothing the release does not have" publish.log
        if grep -E "release (upload|delete-asset)" calls.log; then exit 1; fi

        # a new Qt minor
        release
        export QT=6.13.0
        needs_rebuild
        build 613
        publish
        whole
        test -e remote/quickshell-0.3.2-1.rekta.qt613.fc45.x86_64.rpm
        test ! -e remote/quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm
        finish
        needs_nothing

        # a mirror behind gives an older build, which replaces nothing
        release
        export KWIN45=6.8.4
        build 612
        publish
        test ! -s output
        test -e remote/rekta-shell-1.0-1.qt612.kwin6.8.5.fc45.x86_64.rpm
        test ! -e remote/rekta-shell-1.0-1.qt612.kwin6.8.4.fc45.x86_64.rpm

        # another KWin series needs a new spec
        release
        export KWIN44=6.9.0 KWIN45=6.9.0
        needs_nothing
        grep -F "::warning::Fedora 45 has KWin 6.9.0, release v1.0 is written for KWin 6.8" stale.log

        # a release made before releases named their KWin is left alone, or it would be rebuilt every day
        release
        rm ./remote/rekta-shell-*
        touch remote/rekta-shell-1.0-1.fc45.x86_64.rpm
        export KWIN45=6.8.10
        needs_nothing
        grep -F "::notice::Fedora 45: release v1.0 was made before" stale.log

        # a released file that no longer matches SHA256SUMS is not listed anew
        release
        echo damaged > remote/quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm
        export KWIN45=6.8.10
        build 612
        if publish; then exit 1; fi
        grep -F "does not match its SHA256SUMS" publish.log

        # one scheduled run as the workflow does it: check, rebuild, publish, COPR, finish
        daily() {
          stale || return 1
          [ -s output ] || return 0
          build "$qt" || return 1
          publish || return 1
          grep -qx published=true output || return 0
          [ -z "$FAKE_COPR_FAILS" ] || return 1
          echo built >> copr.log
          finish || return 1
        }
        state() { ls remote; cat remote/SHA256SUMS; }
        runs() { wc -l < copr.log; }
        FAKE_COPR_FAILS=
        for change in "6.8.10 6.12.1 612" "6.8.5 6.13.0 613"; do
          read -r kwin qtbase qt <<< "$change"
          fedora_moves() { release; export KWIN45=$kwin QT=$qtbase; : > changes; : > copr.log; }
          fedora_moves
          daily
          whole
          state > want

          # whichever change of the release a run dies at, the next one ends in the same state and builds in COPR
          step=1
          while :; do
            fedora_moves
            FAKE_DIE_AT=$step
            if daily; then break; fi
            FAKE_DIE_AT=
            # new files come first and old ones go last: what SHA256SUMS lists is there at every step
            if [ -e remote/SHA256SUMS ]; then (cd remote && sha256sum --check --quiet SHA256SUMS); fi
            daily
            test "$(state)" = "$(cat want)"
            test -s copr.log
            before=$(runs)
            daily
            test "$(runs)" = "$before"
            step=$((step + 1))
            test $step -lt 30
          done
          FAKE_DIE_AT=
          test $step -gt 9

          # a COPR build that never came is made up for
          fedora_moves
          FAKE_COPR_FAILS=1
          if daily; then exit 1; fi
          FAKE_COPR_FAILS=
          daily
          # the release was whole already, so it keeps its SHA256SUMS all the time
          if grep -F "SHA256SUMS --clobber" calls.log; then exit 1; fi
          test "$(state)" = "$(cat want)"
          test "$(runs)" = 1

          # an upload that GitHub left empty gives way to the real file
          fedora_moves
          FAKE_DIE_AT=3
          if daily; then exit 1; fi
          FAKE_DIE_AT=
          empty=rekta-shell-1.0-1.qt$qt.kwin$kwin.fc45.x86_64.rpm
          : > "remote/$empty"
          echo "$empty" > starters
          daily
          test "$(state)" = "$(cat want)"
        done

        # the workflow: daily and by hand, one at a time, the release's own build and install test, publishing after both
        workflow=${../.github/workflows/copr-rebuild.yml}
        for line in "- cron:" "workflow_dispatch:" "group: copr-rebuild" "run: sh packaging/fedora/ci-rebuild.sh stale" \
          "if: needs.check.outputs.tag != '''" "uses: ./.github/workflows/rpm.yml" "secrets: inherit"; do
          grep -F -- "$line" $workflow
        done
        republish=$(sed -n '/^  republish:/,/^  copr:/p' ${../.github/workflows/rpm.yml})
        for line in "if: inputs.tag != '''" "needs: [privacy, shellcheck, build, install-test]" 'sh packaging/fedora/ci-rebuild.sh publish "$TAG" rpms' \
          "contents: write" "sh packaging/fedora/ci-safe-names.sh rpms"; do
          printf '%s\n' "$republish" | grep -F -- "$line"
        done
        finish=$(sed -n '/^  finish:/,$p' ${../.github/workflows/rpm.yml})
        for line in "needs.copr.result == 'success'" "inputs.tag != '''" "needs: copr" "contents: write" 'sh packaging/fedora/ci-rebuild.sh finish "$TAG"'; do
          printf '%s\n' "$finish" | grep -F -- "$line"
        done
        grep -F "if: startsWith(github.ref, 'refs/tags/v') && !inputs.tag" ${../.github/workflows/rpm.yml}
        test "$(grep -cF 'ref: ''${{ inputs.tag }}' ${../.github/workflows/rpm.yml})" = 2
        touch $out
      '';

  # CI keeps Quickshell's RPMs from run to run: ci-build.sh builds them when the cache holds none that fit, takes them when
  # it does, and never uses one that was changed, that another Qt, Fedora or spec saved, or that is another version.
  ci-build-takes-quickshell-from-the-cache-only-when-it-fits =
    pkgs.runCommand "rekta-shell-ci-build-takes-quickshell-from-the-cache-only-when-it-fits"
      { nativeBuildInputs = [ pkgs.git ]; }
      ''
        export HOME=$TMPDIR GIT_CONFIG_NOSYSTEM=1
        mkdir -p repo/packaging/fedora bin && cd repo
        cp ${../packaging/version.sh} packaging/version.sh
        cp ${../packaging/fedora}/ci-build.sh ${../packaging/fedora}/ci-quickshell-cache.sh ${../packaging/fedora}/*.spec \
          ${../packaging/fedora/rekta-shell.rpmlintrc} packaging/fedora/
        chmod u+w packaging/fedora/quickshell.spec
        git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base

        stub() { printf '#!/bin/sh\n%s\n' "$2" > ../bin/$1 && chmod +x ../bin/$1; }
        for program in dnf spectool rpmspec curl rpmlint; do stub $program 'echo noise'; done
        stub rpmspec :
        # a fake RPM file holds its name and version
        stub rpm 'case $1 in
          -E) echo $FEDORA ;;
          -q) echo "_$QT" ;;
          -qp) cat "$4" ;;
        esac'
        stub rpmbuild 'top=''${3#_topdir } name=$(basename $4 .spec)
          echo $name >> $BUILT
          version=$(sed -n "s/^Version: *//p" $4)
          mkdir -p $top/RPMS/x86_64 $top/SRPMS
          for n in $name $name-debuginfo; do echo "$n $version" > $top/RPMS/x86_64/$n-1.x86_64.rpm; done
          echo "$name $version" > $top/SRPMS/$name-1.src.rpm'
        export PATH=$TMPDIR/bin:$PATH BUILT=$TMPDIR/built FEDORA=45 QT=6.12.0

        key() { sh packaging/fedora/ci-build.sh --cache-key; }
        build() { rm -rf ../out "$BUILT"; sh packaging/fedora/ci-build.sh ../out "$@" >/dev/null 2>../log; }
        built() { tr '\n' ' ' < "$BUILT"; }
        files() { (cd ../out && ls | tr '\n' ' '); }
        all="quickshell-1.src.rpm quickshell-1.x86_64.rpm rekta-shell-1.src.rpm rekta-shell-1.x86_64.rpm "

        first=$(key)
        test "$(echo "$first" | wc -l)" = 1
        echo "$first" | grep -Ex 'key=quickshell-[0-9a-f]{64}-fc45-[a-z0-9_]+-qt_6\.12\.0'
        test "$(QT=6.12.1 key)" != "$first"
        test "$(FEDORA=44 key)" != "$first"

        build
        test "$(built)" = "quickshell rekta-shell " && test "$(files)" = "$all" && test ! -e ../cache
        build ../cache
        test "$(built)" = "quickshell rekta-shell " && test "$(files)" = "$all"
        build ../cache
        test "$(built)" = "rekta-shell " && test "$(files)" = "$all"
        cp -r ../cache ../good

        # each leaves the cache unfit: Quickshell is built, and the run ends with a fit cache again
        rebuilds() {
          rm -rf ../cache && cp -r ../good ../cache
          (cd ../cache && eval "$1")
          build ../cache
          test "$(built)" = "quickshell rekta-shell " && test "$(files)" = "$all" || { echo "used the cache after: $1" >&2; exit 1; }
          build ../cache
          test "$(built)" = "rekta-shell "
        }
        resum='sha256sum -- *.rpm > SHA256SUMS'
        rebuilds 'echo damaged >> quickshell-1.x86_64.rpm'
        rebuilds 'rm quickshell-1.x86_64.rpm'
        rebuilds 'rm SHA256SUMS'
        rebuilds 'echo "quickshell 0.3.2" > quickshell-added-1.x86_64.rpm'
        rebuilds "echo 'quickshell 0.0.1' > quickshell-1.x86_64.rpm; $resum"
        rebuilds "echo 'other 0.3.2' > quickshell-1.x86_64.rpm; $resum"
        rebuilds 'echo quickshell-other > key'

        # another Qt, or another spec, is another key
        cp -r ../good/. ../cache
        QT=6.13.0 build ../cache
        test "$(built)" = "quickshell rekta-shell "
        rm -rf ../cache && cp -r ../good ../cache
        echo '# changed' >> packaging/fedora/quickshell.spec
        build ../cache
        test "$(built)" = "quickshell rekta-shell "

        # only a push to main writes the cache, and a tag or a rebuild of one does not read it
        workflow=${../.github/workflows/rpm.yml}
        grep -F "github.event_name == 'push' && github.ref == 'refs/heads/main' &&" $workflow
        grep -F "if: \''${{ !startsWith(github.ref, 'refs/tags/') && !inputs.tag }}" $workflow
        touch $out
      '';

  # The Quickshell spec builds the pinned tarball and nothing else: a download that differs from the pinned sum ends the
  # build before it starts, and the build leaves out the crash handler (cpptrace is not in Fedora). The release names the
  # Qt minor of the build, so a rebuild against a newer Qt is a different package for dnf.
  quickshell-spec-pins-its-source =
    pkgs.runCommand "rekta-shell-quickshell-spec-pins-its-source"
      {
        nativeBuildInputs = [ pkgs.rpm ];
      }
      ''
        mkdir sources
        rpmspec -P --define "_sourcedir $PWD/sources" ${../packaging/fedora/quickshell.spec} 2>/dev/null > expanded
        for qt in 6.11.3 6.12.1 6.13.0; do
          rpmspec -P --define "_qt6_version $qt" --define "dist .fc45" --define "_sourcedir $PWD/sources" ${../packaging/fedora/quickshell.spec} 2>/dev/null > expanded-qt
          minor=$(echo $qt | cut -d. -f2)
          grep -Ex "Release:[[:space:]]+1\.rekta\.qt6$minor\.fc45" expanded-qt
        done
        grep -E '^Release:[[:space:]]+1\.rekta' expanded
        grep -F 'archive/v0.3.2.tar.gz#/quickshell-0.3.2.tar.gz' expanded
        grep -F -e '-DCRASH_HANDLER=OFF' expanded
        line=$(grep -F 'sha256sum --check' expanded)
        echo "$line" | grep -F 'f14115a73c9fff6aa6399f924b632e88c3ce2cead2657f814a7825341f35baad  '
        printf 'a download that is not the release' > sources/quickshell-0.3.2.tar.gz
        if sh -c "$line"; then echo "a wrong download passed the check" >&2; exit 1; fi
        touch $out
      '';

  # A run's totals come from the file only the runner writes: the bus daemon's stderr shares the log and may stand before "Totals:" as a half line.
  # dbus-run-session and dbus-send are stand-ins, and the runner prints such a half line before its totals (or a failure).
  qml-test-runner-reads-its-own-result-file =
    pkgs.runCommand "rekta-shell-qml-test-runner-reads-its-own-result-file" { }
      ''
        script=${../tests/run-qml-tests.sh}
        mkdir -p bin root/shell root/tests && touch root/tests/tst_ok.qml root/tests/tst_bad.qml session.conf
        printf '//@ pragma DefaultEnv QV4_GC_TIMELIMIT = 7\n' > root/shell/shell.qml
        printf '#!/bin/sh\nwhile [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n' > bin/dbus-run-session
        printf '#!/bin/sh\n' > bin/dbus-send
        cat > bin/runner <<'RUNNER'
        #!/bin/sh
        while [ $# -gt 0 ]; do
          case $1 in -o) case $2 in -,txt) ;; *) result=''${2%,txt} ;; esac; shift ;; -input) input=$2 ;; esac
          shift
        done
        echo "collects with $QV4_GC_TIMELIMIT" >> "$HOME/gc"
        printf 'dbus-daemon[189]: ' >&2
        sleep 0.2
        case $input in
        *tst_bad.qml) printf 'FAIL!  : tst_bad::test_x() boom\nTotals: 1 passed, 1 failed, 0 skipped, 0 blacklisted\n' | tee "$result"; exit 1 ;;
        *) printf 'Totals: 3 passed, 0 failed, 0 skipped, 0 blacklisted\n' | tee "$result" ;;
        esac
        RUNNER
        chmod +x bin/*
        export PATH=$PWD/bin:$PATH HOME=$PWD QMLTESTRUNNER=$PWD/bin/runner DBUS_SESSION_CONFIG=$PWD/session.conf NIX_BUILD_CORES=1

        sh $script $PWD/root tst_ok.qml > ok.out
        grep -Fx "Totals: 3 passed, 0 failed, 0 skipped, 0 blacklisted" ok.out
        # The tests run with the garbage collection the shell's own file asks for.
        grep -Fx "collects with 7" gc

        if sh $script $PWD/root tst_ok.qml tst_bad.qml > bad.out; then exit 1; fi
        grep -Fx "Totals: 4 passed, 1 failed, 0 skipped, 0 blacklisted" bad.out
        grep -Fx "tst_bad: FAIL!  : tst_bad::test_x() boom" bad.out
        if grep "ended without a result" bad.out; then exit 1; fi
        touch $out
      '';

  nested-shot-limits =
    let
      # Stands in for spectacle; its way of behaving comes from the session's environment, as it gets no other.
      screenshooter = pkgs.writeScript "screenshooter-stand-in" ''
        #!${pkgs.python3}/bin/python3
        import os, sys, time
        picture = sys.argv[sys.argv.index("--output") + 1]
        behaviour = os.environ["STAND_IN"]
        log = os.environ["STAND_IN_LOG"]
        open(log + ".pid", "w").write(str(os.getpid()))
        if behaviour == "works":
            os.mkdir(log + ".running")
            time.sleep(0.05)
            open(picture, "w").write("whole picture")
            os.rmdir(log + ".running")
            sys.exit(0)
        open(picture, "w").write("half a pic")
        if behaviour == "fails":
            sys.exit(3)
        held = []
        # Bounded, so a tool that forgot its limit cannot take the builder's memory.
        for _ in range(40 if behaviour == "grows" else 0):
            held.append(bytearray(b"x") * (10 << 20))
            time.sleep(0.02)
        time.sleep(30)
      '';
      shot = pkgs.callPackage ./nested-shot.nix {
        inherit screenshooter;
        memoryLimitMiB = 200;
        timeLimitSeconds = 4;
      };
    in
    pkgs.runCommand "rekta-shell-nested-shot-limits" { } ''
      export TMPDIR=$PWD/tmp
      mkdir -p tmp/rekta-nested.one pictures
      run() {
        printf 'STAND_IN=%s\nSTAND_IN_LOG=%s\n' "$1" "$PWD/stand-in" > tmp/rekta-nested.one/session.env
        status=0
        ${shot}/bin/rekta-nested-shot "pictures/$2" > out.log 2>&1 || status=$?
      }
      nothing_left() { test -z "$(ls -A pictures)"; }

      # a program that hangs is ended after the time limit, and leaves no half picture
      run hangs hung.png
      test "$status" = 1
      grep -F "spectacle took longer than 4 s and was ended; no picture was written" out.log
      nothing_left

      # a program that grows is ended at the memory limit, before the time limit
      run grows grown.png
      test "$status" = 1
      grep -F "spectacle used more than 200 MiB of memory and was ended; no picture was written" out.log
      nothing_left

      # a program that fails leaves no half picture either
      run fails failed.png
      test "$status" = 1
      grep -F "spectacle ended with status 3 and no picture was written" out.log
      nothing_left

      # a program never outlives a tool that is killed outright
      printf 'STAND_IN=hangs\nSTAND_IN_LOG=%s\n' "$PWD/stand-in" > tmp/rekta-nested.one/session.env
      rm -f stand-in.pid
      ${shot}/bin/rekta-nested-shot pictures/killed.png > out.log 2>&1 &
      tool=$!
      for _ in $(seq 100); do [ -s stand-in.pid ] && break; sleep 0.05; done
      read -r program < stand-in.pid || [ -n "$program" ]
      kill -KILL $tool
      running() { grep -q '^State:[[:space:]]*[RSD]' "/proc/$program/status" 2>/dev/null; }
      for _ in $(seq 100); do running || break; sleep 0.05; done
      if running; then exit 1; fi
      rm -rf pictures/.rekta-nested-shot.*

      # 16 calls at once give 16 pictures, one after the other: the stand-in fails when two run together
      printf 'STAND_IN=works\nSTAND_IN_LOG=%s\n' "$PWD/stand-in" > tmp/rekta-nested.one/session.env
      calls=()
      for i in $(seq 16); do
        ${shot}/bin/rekta-nested-shot "pictures/$i.png" > "$i.log" 2>&1 &
        calls+=($!)
      done
      for call in "''${calls[@]}"; do wait "$call"; done
      test "$(ls -A pictures | wc -l)" = 16
      test "$(cat pictures/16.png)" = "whole picture"
      touch $out
    '';

  # The release script keeps the base and orders session releases for dnf; rpm's own comparison is the judge.
  release-schema =
    pkgs.runCommand "rekta-shell-release-schema"
      {
        nativeBuildInputs = [
          pkgs.git
          pkgs.rpm
        ];
      }
      ''
                export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
                export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
                git init -q --bare origin.git
                git init -q -b main repo && cd repo
                mkdir -p scripts packaging/fedora bin
                cp ${../scripts/release.sh} scripts/release.sh
                cp ${../packaging/version.sh} packaging/version.sh
                cp ${../packaging/fedora/ci-check-tag.sh} packaging/fedora/ci-check-tag.sh
                cp ${../packaging/fedora/ci-build.sh} packaging/fedora/ci-build.sh
                cp ${../packaging/fedora/ci-safe-names.sh} packaging/fedora/ci-safe-names.sh
                cp ${../packaging/fedora/rekta-shell.spec} packaging/fedora/rekta-shell.spec
                chmod +x scripts/release.sh
                printf '#!/bin/sh\nexit 0\n' > scripts/scan-secrets.sh && chmod +x scripts/scan-secrets.sh
                printf 'title\n\nWhat is new.\n\n## Auf Deutsch\n\n"Das ist neu."\n\n## Shell\n- A point\n' > "$TMPDIR/notes"
                # gh as a stand-in that reports every workflow green, and a failed rebuild of the last release, which does not count
                printf '#!/bin/sh\nprintf "privacy completed success\\nnix completed success\\nrpm completed success\\ncopr-rebuild completed failure\\n"\n' > "$TMPDIR/gh"
                chmod +x "$TMPDIR/gh"; export PATH=$TMPDIR:$PATH
                git add -A && git commit -qm base && git remote add origin ../origin.git && git push -q origin main

                version() { sh packaging/version.sh "$1"; }
                newer() { test "$(rpm --eval "%{lua: print(rpm.vercmp('$1', '$2'))}")" = 1; }
                release() { git push -q origin main; bash scripts/release.sh "$@"; }

                # what rekta-update shows of a release is there in both languages, or there is no release
                refused_notes() { # <what is missing>
                  if release "$TMPDIR/incomplete" 2> "$TMPDIR/err"; then echo "notes without $1 were accepted" >&2; exit 1; fi
                  grep -F "the notes have no $1" "$TMPDIR/err"
                  test -z "$(git tag -l)"
                }
                sed '/Das ist neu/d' "$TMPDIR/notes" > "$TMPDIR/incomplete"
                refused_notes "German paragraph"
                sed '/What is new/d' "$TMPDIR/notes" > "$TMPDIR/incomplete"
                refused_notes "paragraph below the title line"
                { cat "$TMPDIR/notes"; printf '\n## Before you update on Fedora\n- Look here first\n'; } > "$TMPDIR/incomplete"
                refused_notes "German points"
                sed 's/^"Das ist neu."$/&\n\n- Sieh zuerst hier nach/' "$TMPDIR/incomplete" > "$TMPDIR/hinted"
                release "$TMPDIR/hinted" --dry-run >/dev/null
                # longer than a pipe holds, so a reader that stops early breaks the writer off
                points=$(seq -f '- Point %g' 20000)
                { sed '/^- Sieh/q' "$TMPDIR/hinted"; printf '%s\n' "$points"; sed '1,/^- Sieh/d' "$TMPDIR/hinted"; } > "$TMPDIR/long"
                release "$TMPDIR/long" --dry-run >/dev/null
                { cat "$TMPDIR/incomplete"; printf '%s\n' "$points"; } > "$TMPDIR/long" && mv "$TMPDIR/long" "$TMPDIR/incomplete"
                refused_notes "German points"

                base=$(version base)
                RELEASE_STAMP=20261122.1830 release "$TMPDIR/notes" >/dev/null
                first=$(version rpm)
                test "$(version base)" = "$base"
                test "$(version tag)" = "$base+20261122.1830.$(git rev-parse --short=7 HEAD~1)"
                git tag -l "v$(version tag)" | grep -Fx "v$(version tag)"
                git check-ref-format "refs/tags/v$(version tag)"
                sh packaging/fedora/ci-check-tag.sh "v$(version tag)"

                # a snapshot's build directory and tarball keep to characters a QUrl leaves alone, as the tests build file URLs from the path
                safe=rekta-shell-$(version safe)
                rpmspec -P packaging/fedora/rekta-shell.spec 2>/dev/null > "$TMPDIR/expanded"
                grep -Fx "cd '$safe'" "$TMPDIR/expanded"
                grep -F "/archive/v$(version tag)/$safe.tar.gz" "$TMPDIR/expanded"
                grep -F "/$safe.tar.gz" "$TMPDIR/expanded"
                grep -Fx 'version=$(sh packaging/version.sh safe)' packaging/fedora/ci-build.sh
                grep -F -- '--prefix="rekta-shell-$version/" -o "$top/SOURCES/rekta-shell-$version.tar.gz"' packaging/fedora/ci-build.sh
                printf %s "$safe" | grep -Ex '[A-Za-z0-9._-]+'

                git commit -q --allow-empty -m work
                RELEASE_STAMP=20261122.1900 release "$TMPDIR/notes" >/dev/null
                second=$(version rpm)
                git commit -q --allow-empty -m more
                RELEASE_STAMP=20261123.0900 release "$TMPDIR/notes" >/dev/null
                third=$(version rpm)
                git commit -q --allow-empty -m newer
                release 0.9.0 "$TMPDIR/notes" >/dev/null
                newbase=$(version rpm)
                test "$newbase" = 0.9.0
                test "$(version tag)" = 0.9.0

                newer "$first" "$base"
                newer "$second" "$first"
                newer "$third" "$second"
                newer "$newbase" "$third"
                newer 0.1.6 "$third"

                # a release names the Qt and the KWin it was built against, and a rebuild of it sorts above what it replaces
                # and below the next release, whatever that one was built against
                rpmspec -P --define "_qt6_version 6.12.1" --define "_kwin_version 6.8.10" packaging/fedora/rekta-shell.spec 2>/dev/null > "$TMPDIR/expanded"
                grep -Ex 'Release:[[:space:]]+1\.qt612\.kwin6\.8\.10' "$TMPDIR/expanded"
                for fc in fc44 fc45; do
                  newer $first-1.qt612.kwin6.8.5.$fc $first-1.$fc
                  newer $first-1.qt613.kwin6.8.5.$fc $first-1.qt612.kwin6.8.5.$fc
                  newer $first-1.qt610.kwin6.8.5.$fc $first-1.qt69.kwin6.8.5.$fc
                  newer $first-1.qt612.kwin6.8.5.$fc $first-1.qt612.kwin6.8.4.$fc
                  newer $first-1.qt612.kwin6.8.10.$fc $first-1.qt612.kwin6.8.9.$fc
                  newer $second-1.qt612.kwin6.8.4.$fc $first-1.qt613.kwin6.8.10.$fc
                done

                # our Quickshell replaces a third-party build of its version and of the 0.2 series, and gives way to the next one
                # and a rebuild against a newer Qt (its minor is in the release) replaces the one before it, minors compared as numbers
                for fc in fc44 fc45; do
                  newer 0.3.2-1.rekta.qt612.$fc 0.3.2-1.$fc
                  newer 0.3.2-1.rekta.qt612.$fc 0.2.1^git20260209.dacfa9d-6.$fc
                  newer 0.3.3-1.$fc 0.3.2-1.rekta.qt612.$fc
                  newer 0.3.3-1.rekta.qt612.$fc 0.3.2-1.rekta.qt612.$fc
                  newer 0.3.2-1.rekta.qt613.$fc 0.3.2-1.rekta.qt612.$fc
                  newer 0.3.2-1.rekta.qt610.$fc 0.3.2-1.rekta.qt69.$fc
                  newer 0.3.2-1.rekta.qt69.$fc 0.3.2-1.$fc
                  newer 0.3.3-1.$fc 0.3.2-1.rekta.qt613.$fc
                done

                git commit -q --allow-empty -m lower
                if release 0.2.0 "$TMPDIR/notes" 2>/dev/null; then echo "a lower base was accepted" >&2; exit 1; fi

                git commit -q --allow-empty -m same
                if release 0.9.0 "$TMPDIR/notes" 2>"$TMPDIR/err"; then echo "the current base was accepted again" >&2; exit 1; fi
                grep -F "not above" "$TMPDIR/err"
                git commit -q --allow-empty -m tenth
                release 0.10.0 "$TMPDIR/notes" >/dev/null
                test "$(version base)" = 0.10.0
                newer 0.10.0 0.9.0

                # release assets keep to characters GitHub leaves alone, and SHA256SUMS then names files that exist
                mkdir assets && cd assets
                touch "rekta-shell-0.1.5^20261122.1830gitabc1234-1.fc45.x86_64.rpm" "rekta-shell-0.1.5^20261122.1830gitabc1234-1.fc45.src.rpm"
                sh ../packaging/fedora/ci-safe-names.sh .
                ls > "$TMPDIR/names"
                test "$(cat "$TMPDIR/names")" = "rekta-shell-0.1.5.20261122.1830gitabc1234-1.fc45.src.rpm
        rekta-shell-0.1.5.20261122.1830gitabc1234-1.fc45.x86_64.rpm"
                sha256sum *.rpm > SHA256SUMS && sha256sum --check SHA256SUMS >/dev/null
                cd ..

                # the release holds every binary RPM of both Fedoras, each package's SRPM of the newest one and rekta-update; SHA256SUMS names exactly those
                mkdir rel && cd rel
                for fcqt in fc44:qt611 fc45:qt612; do
                  fc=''${fcqt%:*}; qt=''${fcqt#*:}
                  touch quickshell-0.3.2-1.rekta.$qt.$fc.x86_64.rpm quickshell-0.3.2-1.rekta.$qt.$fc.src.rpm rekta-shell-1.0-1.$fc.x86_64.rpm \
                    rekta-shell-1.0-1.$fc.src.rpm rekta-shell-fonts-1.0-1.$fc.noarch.rpm
                done
                printf update > rekta-update
                LC_ALL=C sh ${../packaging/fedora/ci-release-assets.sh} . > "$TMPDIR/assets"
                test "$(cat "$TMPDIR/assets")" = "quickshell-0.3.2-1.rekta.qt611.fc44.x86_64.rpm
        quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm
        rekta-shell-1.0-1.fc44.x86_64.rpm
        rekta-shell-1.0-1.fc45.x86_64.rpm
        rekta-shell-fonts-1.0-1.fc44.noarch.rpm
        rekta-shell-fonts-1.0-1.fc45.noarch.rpm
        quickshell-0.3.2-1.rekta.qt612.fc45.src.rpm
        rekta-shell-1.0-1.fc45.src.rpm
        rekta-update
        SHA256SUMS"
                test "$(wc -l < SHA256SUMS)" -eq 9
                sha256sum --check SHA256SUMS >/dev/null
                cd ..

                # the SRPM of the newest Fedora, by number, even when an older one was built against a newer KWin
                mkdir srpm && cd srpm
                touch quickshell-0.3.2-1.rekta.qt613.fc44.src.rpm quickshell-0.3.2-1.rekta.qt612.fc45.src.rpm \
                  rekta-shell-1.0-1.qt612.kwin6.8.6.fc44.src.rpm rekta-shell-1.0-1.qt612.kwin6.8.5.fc45.src.rpm
                printf update > rekta-update
                sh ${../packaging/fedora/ci-release-assets.sh} . > "$TMPDIR/assets" 2>/dev/null
                test "$(grep src "$TMPDIR/assets")" = "quickshell-0.3.2-1.rekta.qt612.fc45.src.rpm
        rekta-shell-1.0-1.qt612.kwin6.8.5.fc45.src.rpm"
                cd ..

                # the matrix builds and tests Fedora 44 and 45, builds copy every Quickshell and rekta-shell package but the debug ones, and a release waits for every run
                grep -F 'echo "fedora=[\"44\",\"45\"]"' ${../.github/workflows/rpm.yml}
                grep -Fx '    needs: [privacy, shellcheck, build, install-test]' ${../.github/workflows/rpm.yml}
                grep -F 'quickshell*.rpm "$top"/RPMS/*/rekta-shell*.rpm; do' packaging/fedora/ci-build.sh
                grep -F '*-debuginfo-* | *-debugsource-*) ;;' packaging/fedora/ci-build.sh
                # Quickshell is built before rekta-shell, from the spec that pins its source, and the release step takes its files from the one script
                q=$(grep -nF 'rpmbuild -ba --define "_topdir $top" "$quickshell_spec"' packaging/fedora/ci-build.sh | cut -d: -f1)
                r=$(grep -nF 'rpmbuild -ba --define "_topdir $top" "$spec"' packaging/fedora/ci-build.sh | cut -d: -f1)
                test -n "$q" && test -n "$r" && test "$q" -lt "$r"
                grep -Fx 'quickshell_spec=packaging/fedora/quickshell.spec' packaging/fedora/ci-build.sh
                grep -F 'ci-release-assets.sh rpms' ${../.github/workflows/rpm.yml}
                touch $out
      '';

  formatting = pkgs.runCommand "rekta-shell-nixfmt" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
    find ${self} -name '*.nix' -print0 | xargs -0 nixfmt --check
    touch $out
  '';
}
