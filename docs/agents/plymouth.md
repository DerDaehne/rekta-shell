# Plymouth themes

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
