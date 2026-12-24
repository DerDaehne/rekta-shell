# C++ modules (`plugins/`)

The clipboard module, `plugins/clipboard/`, is described with its history and surface in [services.md](services.md).

- `plugins/dbus/` is the shell's DBus module `RektaShell.DBus` (C++, QtDBus and QtQml only):
  one type, `DBusConnection`, with a bus connection of its own per instance, listens to
  signals, calls methods typed by a full D-Bus signature, owns names and sends signals. The root
  CMake project builds it; `nix/package.nix` builds that project from the same pkgs
  as Quickshell, and the package refuses a Quickshell with another Qt; the wrapper,
  the nested session and `rekta-qmllint` put it on the import path. An `ay` arrives as an ArrayBuffer, not as a list
  of numbers, and a message of more than 100,000 values is refused.
  A received message is freed on QtDBus's own thread (`freeOnBusThread`, Qt's private API): freed on another one after a flood, the connection
  would never read again.
  The QML tests run on a private bus (`dbus-run-session`) with `tests/counterpart/` (QtDBus
  alone) as the other end.
- `plugins/apps/` is the module `RektaShell.Apps` (C++, QtCore and QtQml only), built and put on the
  import path like the DBus module: the singleton `AppEntries`, the desktop entries of the applications
  directories, read off the GUI thread and again only for files that changed, watched with inotify only
  in those directories and at the links on their way. Every place that lists, starts or names apps reads
  it, never Quickshell's `DesktopEntries`, whose watcher rescans on any file in a parent directory up to
  `/` (`apps-come-from-app-entries` guards it).
- `plugins/notices/` is the module `RektaShell.Notices` (C++, QtGui and KWindowSystem), what the notification server in
  `shell/services/` cannot do in QML: `ActivationTokens` asks the compositor for the token an action sends along (KWin
  grants it to the client that got the last press; KWindowSystem's Wayland plugin has to be on `QT_PLUGIN_PATH`), and
  `NoticeFolder` keeps the session's notifications and the pictures sent as pixels in
  `$XDG_RUNTIME_DIR/rekta-shell/notices`: `notices.jsonl`, a line for the session and one for each notification, to which
  each one is added before its program has its number, and which is written anew at most every 100 ms. `NoticeServer.qml` is the bus side, `shell/Notices/Received.js` bounds what a
  program sends, `NoticeKeeper.qml` brings the notifications back after a restart. Nothing imports Quickshell's
  notification service, whose `DesktopEntries` watcher would start again (`notices-wiring` guards it).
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
