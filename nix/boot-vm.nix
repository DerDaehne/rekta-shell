{
  lib,
  modulesPath,
  pkgs,
  config,
  ...
}:

# A small VM for the boot splash alone: Plymouth in the initrd and a LUKS device whose passphrase holds the boot at its prompt.
# Which splash it shows is bootVm.splash; the runner (run-boot-vm.nix) formats the LUKS image and passes it in.
let
  # A theme whose plugin does not exist: Plymouth cannot load it and has to fall back to its text mode.
  missingTheme = pkgs.runCommand "missing-plymouth-theme" { } ''
    mkdir -p $out/share/plymouth/themes/missing
    cat > $out/share/plymouth/themes/missing/missing.plymouth <<THEME
    [Plymouth Theme]
    Name=missing
    ModuleName=no-such-plugin

    [no-such-plugin]
    THEME
  '';
in
{
  imports = [ "${modulesPath}/virtualisation/qemu-vm.nix" ];

  options.bootVm.splash = lib.mkOption {
    type = lib.types.enum [
      "spinner"
      "rekta"
      "rekta-light"
      "missing"
    ];
    description = "The boot splash the VM shows: Plymouth's own spinner, the two rekta themes (through programs.rekta-shell.plymouth) or a theme that cannot load.";
  };

  config = lib.mkMerge [
    {
      nixpkgs.hostPlatform = "x86_64-linux";
      system.stateVersion = "26.11";

      virtualisation = {
        memorySize = 1024;
        qemu.forceAccel = true;
        # The graphics device comes from the runner, which sets its resolution.
        qemu.options = [
          "-vga none"
          "-display none"
        ];
      };

      # The runner attaches a LUKS image with this serial number, formatted with a public test passphrase.
      # qemu-vm.nix empties the LUKS devices at its VM override priority; this one is stronger.
      boot.initrd.luks.devices = lib.mkOverride 5 {
        boot-proof.device = "/dev/disk/by-id/virtio-LUKSPROOF";
      };
      boot.initrd.kernelModules = [ "virtio_gpu" ];

      # With a serial console on the kernel command line Plymouth forces its text mode; the serial shell for the
      # runner's questions after the boot is started by hand instead.
      virtualisation.qemu.consoles = [ "tty0" ];
      systemd.services."serial-getty@ttyS0".wantedBy = [ "multi-user.target" ];

      services.getty.autologinUser = "root";
    }

    (lib.mkIf (config.bootVm.splash == "spinner") {
      boot.plymouth = {
        enable = true;
        theme = "spinner";
      };
    })

    (lib.mkIf (config.bootVm.splash == "missing") {
      boot.plymouth = {
        enable = true;
        theme = "missing";
        themePackages = [ missingTheme ];
      };
    })

    (lib.mkIf (lib.hasPrefix "rekta" config.bootVm.splash) {
      programs.rekta-shell.plymouth = {
        enable = true;
        theme = if config.bootVm.splash == "rekta-light" then "light" else "dark";
      };
    })
  ];
}
