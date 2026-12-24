# The rekta session and the lock screen

- `session/` holds the rekta session's files: its desktop entry, the start script
  (`XDG_SESSION_DESKTOP=rekta`, then `startplasma-wayland`),
  `rekta-shell.service` and the drop-ins that skip plasmashell and pull the shell into
  `plasma-workspace.target`. A drop-in on `plasma-kwin_wayland.service` runs Plasma's
  KWin command through `libexec/rekta-kwin`, which only in the rekta session puts the
  `rekta-kwin` directories (`kwin/`: effects, the window switcher `tabbox/rekta-recent` (its `ShellLook` reads the
  shell's look from `rekta.State1`), kwinrc defaults, `rekta-fadeback`, `rekta-metahold`, `rekta-reflow`), the
  Rekta module, `RektaShell.DBus`, the `org.kde.desktop` controls style and
  `PLASMA_DEFAULT_SHELL=rekta-lockscreen` into KWin's environment; the
  `kwin-drop-in-follows-plasma` check fails once Plasma's command changes. In the same way
  a drop-in on `plasma-kded6.service` runs kded6 through `libexec/rekta-kded`, which only
  in the rekta session puts `share/rekta-kded` (a `kded5rc` that keeps KDE's media
  controller `mprisservice` unloaded, so the media keys reach the shell alone) before
  `XDG_CONFIG_DIRS`; `kded-drop-in-follows-plasma` guards it. A drop-in on
  `plasma-ksplash.service` runs `ksplashqml` through `libexec/rekta-ksplash`, which only
  in the rekta session hands it the splash package `share/rekta-kwin/splash/rekta-splash`
  by its path (Plasma lists nothing), the Rekta module, `QML_XHR_ALLOW_FILE_READ=1` and the
  paths of the Nix defaults, `settings.json` and `kdeglobals` as its last three arguments, which
  `SplashPrefs` reads for the theme, ground, contrast and reduced motion of the shell the splash fades
  onto; `ksplash-drop-in-follows-plasma` guards it. The package
  installs them with their paths filled in (`share/wayland-sessions`, `libexec`,
  `lib/systemd/user`).
- `rekta-reflow` (`kwin/reflow/`) glides windows that something other than the hand re-arranges, by the rules of `WindowGlide`
  in the Rekta module. It sets off as KWin announces a new place (`frameGeometryAboutToChange`), before the program has
  drawn it, and hides the new picture until the end of the way. Where a gliding window is it says in the window data
  `GlidingBoxRole` (`kwin/glidingbox.h`), by which `rekta-fadeback` blurs behind a see-through one. With
  `QT_LOGGING_RULES=rekta.reflow.debug=true` in KWin's environment it logs each window as it sets off, turns, gives up on a
  slow program and arrives, and each new window as it shows: one that opens stays out of sight until the others have made room.
- Tiling is an option of the rekta session (Krohnkite, off by default): the switch is the file `kwin/tiling/kwinrc`, installed as
  `share/rekta-kwin/kwin-tiling/kwinrc` only by `programs.rekta-shell.tiling.enable` (with `tiling.settings` appended as
  `[Script-krohnkite]`) and by the RPM `rekta-shell-tiling-krohnkite`; `rekta-kwin` puts that directory on `XDG_CONFIG_DIRS` where it exists.
  The RPM takes the script from its project's release, pinned by sha256 in the spec (change version and both sums together, and
  read the new file first), without the parts that write into the home directory; NixOS takes `kdePackages.krohnkite`.
  Installing the RPM switches tiling on, so `rekta-update` skips it unless `--tiling` is given or it is installed. `nix run
  .#nested -- --tiling` shows it. `tiling-is-an-option` guards the file, `drop-ins-change-only-rekta` the paths.
- What the person chose for tiling (`tiling`, `tilingWide`, `tilingTall`, `tilingGap` in `settings.json`) reaches KWin through a
  kwinrc the shell writes, `${XDG_STATE_HOME:-~/.local/state}/rekta-shell/kwin/kwinrc`, the last of our directories on KWin's
  `XDG_CONFIG_DIRS`: a key with `[$i]` was chosen and wins over the person's own `kwinrc`, any other is only a default.
  `TilingLayer.js` alone knows Krohnkite's names. `services/Tiling.qml` writes only when a screen that is there would tile
  otherwise, then calls KWin's `reconfigure`: on a real change Krohnkite orders the windows anew, which can swap places.
  Output names stand in that file alone. `tiling-chosen-in-rekta-wins` guards what wins.
- `lockscreen/` is the Plasma shell package `rekta-lockscreen` with only
  `contents/lockscreen/`: Rekta's lock screen, which `kscreenlocker_greet` loads from
  `share/rekta-kwin/plasma/shells/`. The greeter inherits KWin's environment, so it finds
  the package (and `import Rekta`) only in the rekta session; Plasma keeps Breeze's.
  `LockScreen.qml` only adapts the greeter's context; `LockFace` and the singleton `Unlock`
  (one PAM conversation for all monitors) beside it are tested in `tests/tst_lockscreen.qml`
  with a stand-in that behaves like kscreenlocker 6.8.0's authenticator. A module it may miss
  (Plasma's player; `RektaShell.DBus`, which asks the shell's `rekta.Shell` for the count of new
  notifications) is imported only in a file a `Loader` loads, so a missing one never locks anyone
  out; `tst_lockscreen` runs a second time without `RektaShell.DBus`. Try it only in
  the VM: lock with `loginctl lock-session <id>` of the graphical session, inside the guest.
