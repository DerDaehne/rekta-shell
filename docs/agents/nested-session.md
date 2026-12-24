# The nested session

- The nested session runs headless by default: the nested KWin renders into a virtual
  framebuffer (`kwin_wayland --virtual`) and never gets the desktop's display.
  Look at it with `nested-shot`. `--window` restores the window in the desktop (a
  nested KWin window), which takes focus.
- The nested KWin runs without global shortcuts, and KWin then also has no screen
  edges. `--touch-edges` turns both on, so a synthetic finger (KWin's
  `org_kde_kwin_fake_input` on the session's socket) can swipe in from an edge.
  Its kglobalaccel lives inside that KWin on the session's private bus, and its
  input comes only from its own socket (or, with `--window`, from the focused
  window, after the desktop's KWin has run its own shortcuts): the desktop's
  shortcuts stay untouched.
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
