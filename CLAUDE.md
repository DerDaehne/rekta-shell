# rekta-shell — guide for agents

**What this is:** a desktop shell for KDE Plasma 6 on Wayland, built with
Quickshell on KWin, that follows Rekta Design strictly. It runs as a session of
its own next to the regular Plasma session and is distributed as a Nix flake.

**Status:** early development.

**Also read `CLAUDE.local.md` if it exists** — it holds the internal, non-public
working information (board, knowledge base, local environment). It is gitignored.

## Top design goal: strict Rekta fidelity (binding)

- Every visible surface and every motion traces back to a place in Rekta Design
  (its docs and tokens at the pinned commit). Colours, sizes, durations, curves
  and angles come from the generated token module, never as constants in code.
  The one exception is what Rekta itself keeps as literals: its fixed geometry
  (hairlines, the focus ring and the like) and the few numbers of its motion that
  its stylesheet, script or core library write out. These live only in
  `shell/Rekta/Geometry.qml`, each value naming the rule it comes from in Rekta.
- Where Rekta says nothing or contradicts itself, do not invent: report it to
  Rekta Design and wait. Phrase such reports for every platform — Rekta Design
  stays independent of languages, frameworks and tools; this shell is only one
  implementation of it.
- Deliberate deviations from Rekta only with an ADR.

## Second top goal: fast, fluid, small footprint (binding)

- rekta runs as fast and as fluidly as possible, with the smallest possible
  footprint, and loads the system as little as possible.
- Input is never held up: what the user types or presses shows in the next
  frame; motion, searches and model updates follow it, never block it.
- Work on the GUI thread per event stays small; no idle polling or redraws
  while nothing changes. A change must not raise idle CPU or memory: measure
  before and after.

## Never touch the running system (binding)

The maintainer's machine must stay usable at all times. The flake is imported
into the maintainer's NixOS configuration later, by the maintainer.

- No `nixos-rebuild`, `home-manager switch` or `nix profile install`; no writes
  to the real `~/.config`, `~/.local` or `/etc`; no `systemctl` on session units;
  no changes to the running Plasma session.
- Build and check with `nix build` and `nix flake check`. Run the shell only in a
  nested KWin session with an isolated `HOME`, or in a VM built from the flake.
- Stop every process you started (nested KWin, quickshell, VMs) before finishing.
- Agents never open a window on the maintainer's desktop: the nested session
  and the VM run headless by default. `--window` only when the maintainer asks
  to watch.
- NixOS and home-manager modules are opt-in: every option defaults to off, so
  importing the flake changes nothing until a configuration enables it.

## Public repository — privacy (binding)

This repository is public. **Never** put into files, commits or commit messages:
names of people, email addresses, passwords, API keys/tokens, local paths,
hostnames, IP addresses, hardware or setup details (monitors, GPUs, devices), or
internal board content (ticket comments, note slugs, board columns). Ticket
numbers appear only as `(#<id>)`, in commit subjects and release notes. Device and user values are
module options, never defaults in code. Personal and internal information
belongs in `CLAUDE.local.md`.

- Before every commit run `scripts/scan-secrets.sh` (gitleaks; built-in checks
  for board references, German comments, local home paths and non-noreply
  identities; privacy scan against the local `.privacy-patterns`) and check the
  diff. CI runs the same checks without the private patterns.
- **Never read, copy or symlink `.privacy-patterns`** — not even to get the scan
  to run fully in a worktree: it finds the main checkout's copy on its own, and a
  hit is always reported as file/line/commit plus a pattern number, never the
  pattern text itself.
- Push to the public remote only `main`, only after "Review ok" and a clean scan, and the release tag
  `v<version>` that the coordinator sets at the end of a session.

## Code style (binding)

People should understand intent and behaviour by reading the code.

- **Readable code over comments.** Express intent through clear names, small
  well-named functions or components, explicit types and straightforward control
  flow.
- **Shallow nesting:** at most 2 levels of nested blocks inside a function, 3
  only as a justified exception. Flatten with early returns and extracted
  functions.
- **Short functions:** a function fits on one normal screen (about 40 lines).
- **Comment only what the code cannot say:** a non-obvious _why_, a workaround
  (name the underlying cause), an invariant, or a deliberate simplification
  (`ponytail:` marker with its limit and upgrade path). One short line where
  possible.
- **No comments that** restate the code, narrate changes or reference tickets,
  ADRs, notes or other board content — history belongs in commit messages,
  knowledge in the maintainer's knowledge base.
- **Tests document behaviour:** test names are sentences describing the
  behaviour.
- **English everywhere in the repository:** identifiers, comments, test names,
  commit messages and docs.
- **Lean means no unneeded features or abstractions — not dense code.**
- Reviewers treat violations as findings.

## Way of working (binding)

- Planning and knowledge live in the maintainer's kabai board (kabai MCP, skill
  `/kabai`); details in `CLAUDE.local.md`. The skill applies in full.
- **The `agent_role_instruction` of the column the ticket is in is your role**
  (Refine = refiner without code, In Arbeit = developer, Review = reviewer).
- Only pick up tickets from **Ready** whose `blocks` predecessors are in
  **Abnahme** (acceptance) or **done**.
- Developers move tickets at most to **Review**. A separate review agent (never
  the author) checks; findings → back to In Arbeit, otherwise "Review ok",
  merge, and on to **Abnahme**. **Only the maintainer sets done.**
- Git hygiene: no `git reset --hard`, `git clean` or `git checkout -- .`; do
  mutation probes with `git stash` or a throwaway clone.
- A decision changes? New ADR + `supersedes` link; never rewrite the old ADR.

## Stack and commands

- Quickshell 0.3 (QML) on KWin, KDE Plasma 6, Wayland; a Nix flake. Quickshell
  comes from nixpkgs, so it is built against the same Qt as Plasma; the package
  refuses any Quickshell other than 0.3.x.
- Rekta Design is a flake input pinned to one commit (source only).
- The build is one CMake project at the repository root (ECM `KDEInstallDirs`): it
  builds the DBus, Apps and Picture modules and the KWin effects `rekta-fadeback` and `rekta-metahold` (only
  against KWin 6.8.x) and installs
  the shell, KWin parts, session files and the two starters, filling the `@…@`
  placeholders with `configure_file(@ONLY)`; other programs' paths are cache
  variables (`QUICKSHELL`, `KWIN_WAYLAND_WRAPPER`, …). The flake builds through it
  and adds only wrappers with store paths and `defaults.json`.

```sh
nix flake check   # package, qmllint (warnings fail), token drift, QML tests, modules, nixfmt --check
nix develop       # qs, qmllint, qmlformat, node, gitleaks, jq, nixfmt, rekta-qmllint
nix build         # result/bin/rekta-shell, a wrapper around quickshell --path
nix fmt           # formats the Nix files
nix run .#nested -- [--window] [--outputs N] [--size WxH] [--background solid|rekta|sky] [--touch-edges] [--state FILE [--wait-ready] [--timeout S]] [--a11y] [--kwinrc FILE] [--tiling]   # own KWin, hot reload
nix run .#nested-shot -- <file.png>                         # screenshot of the whole nested desktop (all outputs); one at a time, ended after 20 s or 2 GiB
nix run .#vm -- [--window] [QEMU args]                      # throwaway NixOS VM with Plasma 6, started from the checkout root
nix run .#fedora-vm -- [--window] [--disk <file>] [--rpms <dir>] [QEMU args]   # Fedora 45 test VM for the RPM, from the checkout root
```

- Both run headless by default: the nested KWin renders into a virtual
  framebuffer (`kwin_wayland --virtual`) and never gets the desktop's display,
  the VM runs with `-display none`. Look at them with `nested-shot` or the
  monitor's `screendump`. `--window` restores the window in the desktop (a
  nested KWin window, QEMU's GTK window), which takes focus.
- The nested KWin runs without global shortcuts, and KWin then also has no screen
  edges. `--touch-edges` turns both on, so a synthetic finger (KWin's
  `org_kde_kwin_fake_input` on the session's socket) can swipe in from an edge.
  Its kglobalaccel lives inside that KWin on the session's private bus, and its
  input comes only from its own socket (or, with `--window`, from the focused
  window, after the desktop's KWin has run its own shortcuts): the desktop's
  shortcuts stay untouched.
- `shell/Rekta/` is the QML library (module `Rekta`). `Tokens.qml` is generated from the
  pinned Rekta Design and checked in, like `IconData.js` (the icons, drawn by `Icon.qml`):
  regenerate both with `nix run .#tokens`, never edit them; the `tokens-drift` check
  fails when one differs. QML tests live in `tests/`
  (`nix build .#checks.x86_64-linux.qml-tests -L`). Their contact sheets, pictures for
  people, render only on demand: `nix build .#contact-sheets -L` runs the tests once more
  and its result holds them, e.g. `icon-sheet.png`; the flake check never builds it, and
  the gate skips a test that only renders a sheet; `generator-tests` makes sure the
  generator stops on tokens it cannot map instead of dropping them.
- The shell sets Figtree with Rekta's `ss02` on every text. Qt's `font.features` replaces the whole set, so no text writes its
  own list: it takes `Typeface.features` (or `Typeface.tabular` for figures that stand in columns), and a text that sets
  `font.family` sets its features beside it; the `typeface-sets-ss02` check fails a file that does not.
- `shell/shell.qml` and `settings/shell.qml` set `QV4_GC_TIMELIMIT=0` with a Quickshell pragma (whole garbage collections): Qt 6.12.1 forgets
  live objects in its stepwise ones (QTBUG-152364). The QML tests read the value from there. It goes once nixpkgs and every Fedora built for
  have a Qt with the fix (expected in 6.12.2); a new Quickshell configuration needs it too.
- `rekta-qmllint -I shell <files>` in the dev shell lints exactly like the flake check
  (Qt, Quickshell, the shell's modules and plasma-workspace on the import path, warnings fail).
- `plugins/dbus/` is the shell's DBus module `RektaShell.DBus` (C++, QtDBus and QtQml only):
  one type, `DBusConnection`, with a bus connection of its own per instance, listens to
  signals, calls methods typed by a full D-Bus signature, owns names and sends signals. The root
  CMake project builds it; `nix/package.nix` builds that project from the same pkgs
  as Quickshell, and the package refuses a Quickshell with another Qt; the wrapper,
  the nested session and `rekta-qmllint` put it on the import path.
  The QML tests run on a private bus (`dbus-run-session`) with `tests/counterpart/` (QtDBus
  alone) as the other end.
- `plugins/apps/` is the module `RektaShell.Apps` (C++, QtCore and QtQml only), built and put on the
  import path like the DBus module: the singleton `AppEntries`, the desktop entries of the applications
  directories, read off the GUI thread and again only for files that changed, watched with inotify only
  in those directories and at the links on their way. Every place that lists, starts or names apps reads
  it, never Quickshell's `DesktopEntries`, whose watcher rescans on any file in a parent directory up to
  `/` (`apps-come-from-app-entries` guards it). Quickshell's notification server still starts that
  watcher of its own once a notification names a desktop entry and brings no icon.
- `plugins/picture/` is the module `RektaShell.Picture` (C++, QtGui, QtQuick and QtQml), built and put on the import
  path like the others: `GroundImages` is the image provider `image://ground/<n>` that reads the own picture, so Qt's log
  lines name a number and never its path; `PictureFile` reads a picture's header off the GUI thread (size, orientation, missing or
  unreadable), so the ground of an own picture is read no larger than a screen needs; `GroundCheck` is Rekta's
  `groundSamples`/`groundCheck` ported line for line, run on the thread pool by the settings app alone when a
  picture is chosen. `tst_groundcheck` measures Rekta's `site/sky.webp` against `site/sky.json` from copies in
  `tests/pictures/`, which the `rekta-sky-samples` check keeps equal to the pinned Rekta.
- `plugins/pace/` is the module `RektaShell.Pace` (C++, QtQuick and its private API): `PaceByFrames`, once in the root of `shell/shell.qml`
  and `settings/shell.qml`, replaces Qt Quick's animation driver by `FramePace`. Qt's threaded render loop moves animations by one timer as
  soon as two windows show, at the rate the primary screen had when the program started (`QSGAnimationDriver`,
  `QSGThreadedRenderLoop::startOrStopAnimationTimer`); `FramePace` steps them right before each frame of a window instead, by an even beat it
  keeps per screen (one interval a frame, an eighth of the difference to the clock made up for), so each window moves at the rate of its
  own screen, a changed rate included, and a frame that begins late makes no uneven step. No window begins a frame while the render thread still draws its last one (`WindowFrames`),
  so with screens of different rates in motion each window still draws once a refresh. The beat's rules (`beat.h`, plain C++ with the time
  handed in) are tested by `tests/pace_beat_test.cpp` (check `pace-beat`), as offscreen all windows draw at once. No rate stands in the code. A timer steps them
  only while no window draws. A new Quickshell configuration needs it too. Measure rates with `kscreen-doctor` in the nested session
  (`output.<name>.addCustomMode.<w>.<h>.<mHz>.full`): KWin's virtual outputs start at 60 Hz.
- `plugins/clipboard/` is the module `RektaShell.Clipboard` (C++, QtCore, QtQml and libwayland-client), built and put on the
  import path like the others: `ClipboardWatcher`, the source of the clipboard history, is a client of `ext_data_control_v1`
  (the protocol KWin 6.8 offers; code from wayland-protocols' XML through `wayland-scanner` at build time) on a connection and
  a thread of its own that blocks in `poll`. It sees only copies made while it runs: the selection the protocol sends on
  binding is dropped unread, up to the answer of a sync sent after it, and only then is it `available`. It reads text, HTML,
  a file list and the first picture under byte and time limits (a limit broken drops the whole offer), never an offer that
  carries `x-kde-passwordManagerHint` and never the primary selection, and logs no content. Only `enabled` starts it.
  `tst_clipboard` runs it against `tests/counterpart/`'s `ClipboardCompositor` (libwayland-server, only the seat and this
  protocol); in a nested session `wl-copy [--sensitive]` from nixpkgs' wl-clipboard is the other end.
  `ClipboardHistory` (a list model) owns the watcher and keeps what it reads in memory only: newest first, pinned first, limits on
  entries, bytes and pins, a removal waiting in a bin that `undo()` empties back into the list, until `forget()` at the end of the toast that offers it (`undoWindow` only bounds it), and the entry of the
  program that owned the selection offered again when that program ends, if it still stands. It never writes, logs or sends
  content; `services/Clipboard.qml` sets it from the `clipboard*` settings (off unless `clipboardHistory` is set).
  `shell/ClipboardSurface.qml` shows it on Meta+V, a shortcut taken only while a history is kept: the palette in `shell/Clip/`, built as it
  opens and gone once closed. Toasts, D-Bus and the log never name content; a screen reader hears at most an entry's first 60 characters.
- `shell/services/SystemStats.qml` is the service for processor, memory, graphics and temperature: four quantities with `value`, `available`,
  `reason` and a `series` of the last 24 samples. It talks to KDE's ksystemstats (`org.kde.ksystemstats1`: `sensors`,
  `subscribe`, signal `newSensorData`) over a `RektaShell.DBus` connection of its own per look, made with `createObject` while `watching`
  is true: ksystemstats drops a client only when its bus connection closes and then quits once it was the last, so
  a connection that lives as long as the shell would keep it measuring every 500 ms for good. Only `subscribe` makes a connection a client,
  so a look that ends before the daemon answered keeps its connection, silent, until the answer is in (it subscribes even when the machine
  has none of the sensors). `destroy()` is deferred, so a look ignores whatever still arrives once it is not the current one. One repeating
  timer (`interval`, 1 s) samples all quantities from the last figure each got (ksystemstats sends changes only); it starts with a look's
  first frame, so that frame's figures, which are not measured yet, are never sampled, and a quantity is `available` only once it holds a
  sample. It follows the daemon's `NameOwnerChanged`, reads a frame by length and index (at most 16 entries) and takes only finite
  numbers. `tests/tst_systemstats.qml` runs against `FakeSystemStats` (in `tests/counterpart/`), a ksystemstats stand-in on the test bus that
  remembers its clients by connection, notices one leaving, sends frames addressed to the subscribers and can send raw wrong-typed values.
  `tests/run-qml-tests.sh` gives each private test bus only its own service directory, never the system's: on Fedora the real ksystemstats
  activation file would start the daemon in `%check`.
- `plymouth/` holds the Plymouth themes `rekta` (dark) and `rekta-light` for the start of a device: `rekta.script.in` is the template
  (Rekta's rule for the large busy line at the start of a device: the firmware's logo where Plymouth puts it, the word centred at the
  bottom, the line between them, on every screen); `scripts/generate-plymouth.mjs` writes `rekta/` and `rekta-light/` (descriptor,
  script, the word's picture from Rekta's `figtree-300.ttf`, the line's ink) from the tokens, checked in like `Tokens.qml`: regenerate
  with `nix run .#tokens`, never edit them; `tokens-drift` fails when one differs. The script is written in the subset that Plymouth's
  script language and JavaScript both read, so `generate-plymouth.test.mjs` runs it against stand-ins for Plymouth's script library
  (exact measures for several screens, with and without a logo; the segment at 0, 300 and 900 ms). `plymouth-boot` shows the themes in
  Plymouth itself (its X11 renderer on a virtual screen, as root of a user namespace) and measures the pictures; `nix run
  .#plymouth-shot -- <theme dir> WxH <out.png> [--logo FILE.bmp] [--scale N] [--heads] [--shots N]` writes such a picture (a 24-bit BMP
  stands in for the firmware's logo). The logo is read through `Image()` with a path of `../` to `/sys/firmware/acpi/bgrt/image`, set in
  the descriptor's `[script-env-vars]`; Plymouth has no function for it. Delivery: flake output `rekta-plymouth` (the themes under
  `share/plymouth/themes`), NixOS options `programs.rekta-shell.plymouth.{enable,theme}`, RPM subpackage `rekta-shell-plymouth` (data
  only, no theme chosen); the checks `rekta-plymouth` and `nixos-module-plymouth` guard them. The splash in a real boot, never part
  of `nix flake check`: `nix run .#boot-vm -- [--splash spinner|rekta|rekta-light|missing] [--size WxH] [--efi] [--escape] [--out DIR]`
  boots a small headless NixOS VM (`nix/boot-vm.nix`) that holds at the passphrase of a LUKS image (public test word `rekta`) and writes
  screendumps into `DIR`; `--efi` boots through OVMF, which gives a BGRT with a placeholder logo, SeaBIOS gives none. The VM boots
  without a serial console on the kernel line, because Plymouth forces its text mode with one. `nix run .#fedora-boot-proof --
  build|proof --disk FILE [--packages 'PKG ...']` is the same for the Fedora VM: `build` compiles the RPMs in the guest, `proof`
  installs them, reboots with no theme chosen, runs `plymouth-set-default-theme -R rekta` and reboots, with a picture every half second.
- `sounds/rekta/` is the sound theme `rekta`: Rekta's four figures as WAV files (`docs/sound.md`, "The tone"), written by
  `scripts/generate-sounds.mjs` from the tokens' `sound` and checked in like `Tokens.qml` (`nix run .#tokens`, never edit them;
  `tokens-drift`). A name without a file is silent only with a `<name>.disabled`: libcanberra asks the theme `freedesktop` for whatever
  a theme lacks, `Inherits` or not, and cuts a name at its last dash. `LEVEL` in the generator is the family's one level. Quieter forms
  are files of their own (`-quiet`): `canberra-gtk-play --volume` lowers the person's notification channel for good, so nothing uses it.
  `libexec/rekta-session` puts `share/rekta-session` (a `kdeglobals` with the theme) before `XDG_CONFIG_DIRS`, so the theme is the
  default of the rekta session's programs alone, and one chosen in Plasma's settings wins.
- `shell/services/Sounds.qml` plays the shell's own sounds, a `canberra-gtk-play` process each, so nothing is loaded or connected in
  between; `shell/Notices/SoundBoard.qml` decides (Rekta's table of silence from the tokens, the setting `sounds`, Plasma's
  `[Sounds]`), tested without audio in `tests/tst_sound.qml`. A KDE program plays its notifyrc sound itself and tells the server nothing
  of it, so `play-sound.sh`, which runs every sound, looks there and in the theme first; it plays the figure where a notification's own
  sound fails, and ends each after ten seconds. Try sounds only against a PipeWire of your own with a null sink.
- `session/` holds the rekta session's files: its desktop entry, the start script
  (`XDG_SESSION_DESKTOP=rekta`, then `startplasma-wayland`),
  `rekta-shell.service` and the drop-ins that skip plasmashell and pull the shell into
  `plasma-workspace.target`. A drop-in on `plasma-kwin_wayland.service` runs Plasma's
  KWin command through `libexec/rekta-kwin`, which only in the rekta session puts the
  `rekta-kwin` directories (`kwin/`: effects, the window switcher `tabbox/rekta-recent` (its `ShellLook` reads the
  shell's look from `rekta.State1`), kwinrc defaults, `rekta-fadeback`, `rekta-metahold`), the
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
- Tiling is an option of the rekta session (Krohnkite, off by default): the switch is the file `kwin/tiling/kwinrc`, installed as
  `share/rekta-kwin/kwin-tiling/kwinrc` only by `programs.rekta-shell.tiling.enable` (with `tiling.settings` appended as
  `[Script-krohnkite]`) and by the RPM `rekta-shell-tiling-krohnkite`; `rekta-kwin` puts that directory on `XDG_CONFIG_DIRS` where it exists.
  The RPM takes the script from its project's release, pinned by sha256 in the spec (change version and both sums together, and
  read the new file first), without the parts that write into the home directory; NixOS takes `kdePackages.krohnkite`.
  Installing the RPM switches tiling on, so `rekta-update` skips it unless `--tiling` is given or it is installed. `nix run
  .#nested -- --tiling` shows it. `tiling-is-an-option` guards the file, `drop-ins-change-only-rekta` the paths.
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
- `nixosModules.default` (`nix/nixos-module.nix`) registers that package as session
  and systemd package once `programs.rekta-shell.enable` is set (`plymouth.enable` works on its own, default off);
  `homeManagerModules.default` (`nix/home-module.nix`) is the per-user counterpart.
  Both build the package with the importing configuration's pkgs. The `nixos-module`
  and `home-module` checks evaluate them: with defaults a system's `toplevel` stays
  the same, enabled the session is registered and the typeface Figtree
  installed (`installFont`, default on, `false` to opt out). New options take effect only
  with `enable` (`plymouth.enable` aside): an option may default on once enabled, but importing a module without
  `enable` still changes nothing.
- The nested session is isolated: it starts from an empty environment (allow-list)
  with its own HOME, runtime and config directories and a session bus and a system
  bus of its own, both without services or activation: a call to logind, UPower,
  NetworkManager, BlueZ or RTKit fails there instead of reaching the host, so its
  shell sees no network, Bluetooth, battery or power profiles (try those in the VM).
  `session.env` carries both addresses. Never pass the desktop's environment, runtime
  directory or bus into it: its plugins and config leak in, and portals or wallets
  started there break the real session's services. It runs a PipeWire and WirePlumber
  of its own (config from the store only, no devices, no D-Bus) for KWin's
  screencasts; `mapfile -t s < /tmp/rekta-nested.*/session.env; env -i "${s[@]}" pw-dump`
  shows its graph.
- The nested session reports its state on request, so nobody guesses PIDs: `--state FILE` keeps a JSON in FILE for as
  long as the session runs and deletes it on exit. FILE must not lie directly in `/tmp` or `$TMPDIR` (the shell's file
  watcher rescans there); use a subdirectory. With `--wait-ready` (needs `--state`) the session runs detached, with its
  log in `FILE.log`, and the command prints the JSON and returns once the shell and the three rekta effects stand; it
  exits 1, with the log's tail, if KWin dies or `--timeout S` (default 120) passes, and then every process is stopped
  and only `FILE.log` stays (a clean stop deletes it too). Stop the session by `kill <pids.nested>`: its cleanup stops
  every process in the JSON. Quickshell lives outside KWin's process tree; it is found through the session's own
  `quickshell/by-pid`, and only a PID whose environment names this session's runtime directory counts. `--kwinrc FILE` starts with FILE as the session's own `~/.config/kwinrc`, to show what a person's KWin settings do there. `--a11y` adds an
  AT-SPI bus of the session's own (`at-spi-bus-launcher` and `at-spi2-registryd` from the store, address in
  `buses.a11y`, `null` without the option) and sets `QT_LINUX_ACCESSIBILITY_ALWAYS_ON` for the session; its dbus-broker
  writes two lines to the desktop's journal. The JSON is read with `jq` (in the dev shell):

  ```json
  { "ready": true, "home": "…", "session_env": "…/session.env",
    "sockets": { "wayland": "…", "pipewire": "…" },
    "pids": { "nested": 1, "kwin": 2, "quickshell": 3, "pipewire": 4, "wireplumber": 5, "session_bus": 6,
              "system_bus": 7, "a11y_launcher": null, "a11y_registry": null },
    "buses": { "session": "unix:…", "system": "unix:…", "a11y": null },
    "effects": ["rekta-fadeback", "…"], "ipc": { "start": ["toggle(): void"] }, "actions": ["lock", "…"] }
  ```

  `ipc` is what `quickshell ipc show` lists, `actions` the ids `rekta.Actions1.ListActions` returns.
- `nix run .#vm` is for what a nested session cannot show: session start,
  systemd, the lock screen and global shortcuts. It logs in automatically as the
  test user `rekta` (public test password `rekta`) and mounts the checkout's
  `shell/` read-only at `/mnt/rekta-shell/shell`, so `qs --path
  /mnt/rekta-shell/shell` runs the working tree. The disk image lives in a
  temporary directory that is deleted when the VM exits (monitor `quit`, Ctrl+C,
  SIGTERM to the app, or the closed `--window`); the VM is never built by `nix
  flake check`. There is no GL: Plasma renders in software. Arguments after `--`
  go to QEMU, after an optional leading `--window`; host variables such as
  `QEMU_OPTS` or `SHARED_DIR` are ignored. The test user may `sudo` with its
  password.
- The VM's SDDM offers "Plasma (Wayland)" and "rekta", the session from the
  NixOS module (`programs.rekta-shell.enable`): Plasma's services without
  plasmashell, `rekta-shell.service` in its
  place, with the shell as the VM was built (not the mounted working tree).
  Autologin starts Plasma.
  To switch, log out (`busctl --user call org.kde.Shutdown /Shutdown
  org.kde.Shutdown logout`) and pick the session in the greeter: Tab runs
  Sleep, Restart, Shut Down, Other…, Virtual Keyboard, Desktop Session, user,
  password; Space opens the session list, Down and Return choose. The greeter
  hides its controls after a few seconds without input, and a key pressed then
  may only bring them back: wake it with `sendkey shift` and check the focus
  with a `screendump`.
- Driving the VM from a script: the guest's serial console (a login shell) and
  the QEMU monitor (screenshots, keys) as FIFOs; this works headless.
  `sendkey` is also the reliable way to press Meta in a `--window` VM: the GTK
  window only grabs the keyboard after Ctrl+Alt+G, before that the desktop's
  KWin takes Meta.

  ```sh
  d=$(mktemp -d); mkfifo "$d"/{ser,mon}.{in,out}
  cat "$d/ser.out" > "$d/ser.log" & cat "$d/mon.out" > "$d/mon.log" &
  nix run .#vm -- -serial pipe:"$d/ser" -monitor pipe:"$d/mon" &
  wait_for() { timeout 300 sh -c 'until grep -aq "$1" "$2"; do sleep 1; done' _ "$1" "$d/ser.log"; }
  wait_for 'login:' && printf 'rekta\r' > "$d/ser.in"
  wait_for 'Password:' && printf 'rekta\r' > "$d/ser.in"
  wait_for 'rekta@nixos'                                          # a shell on ttyS0
  printf 'export PAGER=cat SYSTEMD_PAGER=cat\r' > "$d/ser.in"     # a pager would swallow the next commands
  printf 'systemctl --user show-environment\r' > "$d/ser.in"     # output lands in ser.log
  printf 'screendump %s -f png\n' "$d/shot.png" > "$d/mon.in"     # screenshot from the host
  printf 'sendkey meta_l\n' > "$d/mon.in"                         # Meta into the guest
  printf 'quit\n' > "$d/mon.in"; wait; rm -rf "$d"                # stop the VM, remove the FIFOs
  ```

  Plasma is up about half a minute after the login prompt; screenshots and keys
  sent earlier hit the boot screen.

  In the guest the session's Wayland socket is `wayland-1`, not `wayland-0`:
  take the session's variables from `systemctl --user show-environment`, or
  start programs in it with `systemd-run --user`.

  The VM has no sound card unless QEMU gets one: `-audiodev none,id=snd0
  -device intel-hda -device hda-duplex,audiodev=snd0` after `--` gives PipeWire
  a sink and a source. `sendkey` knows the volume and media keys (`volumeup`,
  `audiomute`, `audioplay`, …) but not mic mute or brightness; write those to a
  uinput device in the guest as root (the guest mounts the host's `/nix/store`,
  so a tool built on the host, such as python-evdev, runs there).

  The VM runs NetworkManager, and its user may control it. The wired card shows as
  the cable. Wireless needs virtual radios, all inside the guest: `modprobe
  mac80211_hwsim radios=3` as root, then `hostapd` and `dnsmasq` from the host's
  store (build them on the host; the guest mounts it) as test access points on two of
  the radios, with the guest's firewall stopped for DHCP. Use public dummy SSIDs and
  passphrases only. Never scan, switch or connect on the host.
- `nix run .#fedora-vm` boots a pinned Fedora cloud image (`nix/fedora-vm.nix`; the F45 Beta
  image, one Fedora is enough for a session test (Fedora 44 is covered by the CI install test in its container); it stays on the mirror until F45 is
  released, then the file moves to `releases/45/` and the pin needs the new name and hash;
  the fetched image has no GC root, so a garbage collection may fetch it again) headless on
  KVM with user-mode networking only and no forwarded ports. Like `.#vm` it keeps the
  overlay in a temporary directory that is deleted on exit, ignores host variables and
  hands arguments after `--` to QEMU; `--window` opens a GTK window. cloud-init creates
  the test user `rekta` (password `rekta`, passwordless `sudo`) and the login prompt is on
  ttyS0. A second CD-ROM (label `REKTA_SRC`, mounted at `/mnt/rekta`) holds `src/`, the
  `git archive` of the checkout's tracked files (uncommitted changes to them included;
  untracked and ignored files never), and with `--rpms <dir>` an `rpms/` directory;
  the `fedora-source-iso` check keeps that list equal to `git ls-files`. `--disk <file>`
  keeps the overlay at a path of your choice (its backing file is the image's store path)
  so installed packages survive between runs. The serial console and monitor as FIFOs work
  exactly as in the `.#vm` recipe (`-serial pipe:... -monitor pipe:...`), with the login
  prompt about 100 seconds after QEMU starts. In the guest, `sudo dnf -y
  install @kde-desktop-environment` takes a few minutes and gives KWin 6.8 from the stable updates (never
  enable `updates-testing`: it carries a newer Qt than the Quickshell RPM is built for); after
  `sudo systemctl set-default graphical.target` and a reboot the
  Plasma Login Manager is up. The VM is never built by `nix flake check`.
- The overlay (`overlays.default`) builds `rekta-shell` against the importing
  configuration's nixpkgs.

## Git

- One branch per ticket: `ticket/<id>-<short-slug>`, branched from the current
  `main`. Small commits in English, format
  `feat|fix|chore|docs|ci: <what> (#<ticket-id>)`, one ticket per commit.
- After "Review ok" the review agent merges the ticket branch into `main` with
  `git merge --ff-only` (rebasing onto `main` first if needed) and deletes the
  branch.
- The commit identity comes from the repository configuration (noreply address)
  — never change it.

## Release and RPM artifacts

- `.github/workflows/rpm.yml` runs the privacy scan, builds the RPM and SRPM in a Fedora container for each Fedora
  release of its matrix (`releases` job, one place: 44 and 45, both with KWin 6.8 in `updates`),
  and installs the RPMs in a fresh container of the same release over Fedora's own Quickshell 0.2. A release is
  published only when every build and install test of the matrix passed. Quickshell 0.3.2 is built by us, in the same job
  and after the same `dnf upgrade` as rekta-shell, so both stand on one Qt: `packaging/fedora/quickshell.spec` (name
  `quickshell`, release `1.rekta.qt<minor>%{?dist}` (the Qt minor of the build, from `%{_qt6_version}`, so a rebuild against a newer Qt is a newer package that dnf installs over the old one), which sorts above any other build of that version and of Fedora's 0.2, and below the
  next Quickshell release; the tarball from the project's own server, bound to its sha256 in `%prep`; no crash handler,
  as Fedora has no cpptrace). RPM turns its use of Qt's private API into `Requires: …(Qt_6.N_PRIVATE_API)`, so it
  installs only on the Qt it was built against. `ci-build.sh` copies every `quickshell*` and `rekta-shell*` binary
  RPM (debuginfo and debugsource excluded) and `ci-install-test.sh` installs every one it finds: a new sub-package
  needs no change there. `ci-release-assets.sh` writes `SHA256SUMS` and lists the release's files: every binary RPM and,
  of each package, the SRPM of the newest Fedora. The steps live in `packaging/fedora/ci-*.sh`,
  so the Fedora VM runs the same commands: there, `ci-build.sh` runs in a `git init` copy of the VM's `src/` (a `git archive`
  without `.git`) after `dnf install git`, as the workflow does before the checkout.
- The RPM uses Fedora's own KWin and requires exactly the `kwin-libs` version it was built against
  (`%{_kwin_version}` from `kwin-devel`): KWin 6.8 loads an effect only when its plugin IID names KWin's own
  `major.minor.patch` and skips it otherwise. A Fedora KWin update is therefore held back by `dnf` until an RPM
  built against it is installed; `ci-install-test.sh` checks the pin.
- Build, install test, `rekta-update` and the Fedora VM use only `fedora` and `updates`, never `updates-testing`: it
  carries the next Qt, and Quickshell needs exactly the private-API symbols of the Qt it was built against. A Fedora
  Qt minor that comes after a release is not met by it: `rekta-update` then changes nothing
  until the release's RPMs are rebuilt against that Qt. Whether `dnf upgrade` holds Qt back until then is untried.
- `%check` runs the QML tests against Fedora's Qt, which may be newer than the flake's: a test that
  puts words into a box asserts `truncated` (or that they fit) instead of trusting the text's length.
- `rekta-update` picks, by `rpm -E %fedora` and the architecture, every binary `rekta-shell*` (`-tiling-krohnkite` only with `--tiling` or when installed) and `quickshell` RPM of
  the newest release built for this Fedora (no fixed list; debuginfo, debugsource and SRPMs never), checks each against
  `SHA256SUMS` and installs them in one `dnf --refresh` call: dnf's solver alone decides on KWin, Qt and Plasma, the
  script has no checks of its own for them and only explains a refusal; `allow_downgrade=False` keeps dnf from downgrading them. The installed script first
  hands over to the newest release's own one, checked against `SHA256SUMS`, when that release is newer than the package; a copy run from
  anywhere else, a checkout's too, runs as it is and never hands over. For a Fedora the release has no RPMs for
  it says which it has, in one sentence, exit 1, before any RPM is downloaded. `rekta-update-checks-before-dnf`
  proves this with stubs (44, 45, 43, an invented sub-package, an older Quickshell, a system without Qt, a refusal by dnf).
- Every push to `main` leaves the RPM and SRPM as a workflow artifact named
  `rekta-shell-<version>-fc<release>-<sha7>` (30 days; pull requests 7 days):
  `gh run download <run-id> -n <artifact name>`.
- Tags are `v` plus the spec's `Version` in tag form (`packaging/version.sh tag`; `ci-check-tag.sh` checks it). A tag
  publishes the GitHub release with the RPMs of every Fedora release (the file names carry `.fc44`/`.fc45`), one SRPM
  of each package (the newest Fedora's) and one `SHA256SUMS` over all of them; its notes are the annotated tag's message, and every
  `0.x.y` is a pre-release.
- Release schema (superseding the earlier 0.1.N one, which raised the patch number with every release, 0.1.1 to 0.1.5): the
  SemVer base stays until the maintainer raises it (a beta, 1.0, a large step). At the end of each session the
  coordinator sets one pre-release that only appends date, time and commit: spec `Version: 0.1.5^20261122.1830gitabc1234`
  (Fedora Packaging Guidelines, "Versioning": the caret marks a post-release snapshot, so it sorts after
  `0.1.5` and before `0.1.6`), tag `v0.1.5+20261122.1830.abc1234` (git tags cannot hold `^`, so SemVer build metadata
  spells the same version). Date and time are UTC, so two releases of one day still sort by time. The hash is main's head
  before the release commit. The `release-schema` check proves the order base < session < next session < new base
  with rpm's own comparison.
- `scripts/release.sh [<base>] <notes-file> [--dry-run]` checks main and CI, sets the spec's `Version` (a session
  release without `<base>`, a new base `x.y.z` with it, which must be above the current one), commits, scans and
  tags with the notes as message (format in the script's header); it never pushes, it prints the two pushes.
  Stable releases (`1.0.0` and later) are set by the maintainer only.
- The `copr` job of `rpm.yml` is a second channel next to the GitHub release: after `release` on a `v*` tag,
  `packaging/fedora/ci-copr.sh build rpms <chroot>...` (CI only, not delivered) uploads the newest SRPM of Quickshell and then of
  rekta-shell with `copr-cli build`, which waits for each build and fails with it, so rekta-shell is never built after a
  failed Quickshell. COPR builds the binary RPMs again from the SRPM in its own chroots, signs them, and the spec works out
  the KWin and Qt versions there. The chroots are `fedora-<N>-x86_64` of the `releases` job's matrix, the one place to add a
  Fedora. The job needs the secrets `COPR_LOGIN` and `COPR_TOKEN` and the variables `COPR_USERNAME` and `COPR_TOKEN_EXPIRES`
  (the token's last day, `YYYY-MM-DD`; it lives 180 days, and the script warns 30 days before its end and fails after it);
  without the two secrets it prints a notice and succeeds, so forks and a repository without a COPR stay green. The
  secrets stand only in the one step's `env`; the script writes `~/.config/copr` itself (mode 600) and never prints a value.
  `ci-copr-builds-quickshell-before-rekta-shell` proves it with stand-ins for `dnf` and `copr-cli`. A failure in the job
  leaves the release as it is.
- A release runs only on the KWin and Qt minor it was built against, and rekta-shell's `Release` names both
  (`1.qt<minor>.kwin<version>%{?dist}`), so a rebuild of the same sources is a newer package for dnf and still sorts below
  the next release. `.github/workflows/copr-rebuild.yml` (daily and "Run workflow") keeps the newest GitHub release
  installable without anyone releasing: `packaging/fedora/ci-rebuild.sh stale` compares the names of its files with what
  `fedora` and `updates` offer, and when they differ calls `rpm.yml` with the release's tag, which builds
  that tag's sources and runs the same install test; only then `ci-rebuild.sh publish` puts the newer RPMs into the
  release, renews `SHA256SUMS` and removes what they replace, and the `copr` job follows. From the first change until the
  COPR build is done the release holds the file `rebuild-unfinished` (`ci-rebuild.sh finish` removes it): while it is there
  the next run does the rebuild again, so a run that broke off anywhere is finished. It needs no COPR secrets. A new
  KWin series (6.8 to 6.9) needs a new spec: it only warns. A release from before the names carried the mark is left
  alone. `release.sh` does not count this workflow's runs. `ci-rebuild-replaces-what-fedora-left-behind` proves it with
  stand-ins for `gh` and `docker`. ponytail: a failed rebuild or COPR build is tried again every day, without a limit.
  GitHub switches scheduled workflows off after 60 days without activity.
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
