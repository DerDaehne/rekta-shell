# The NixOS and Fedora VMs

- The VM runs headless by default, with `-display none`. Look at it with the
  monitor's `screendump`. `--window` restores the window in the desktop (QEMU's GTK
  window), which takes focus.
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
