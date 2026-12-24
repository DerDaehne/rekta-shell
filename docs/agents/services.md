# Services: clipboard, system stats, sounds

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
