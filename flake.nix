{
  description = "rekta-shell: a desktop shell for KDE Plasma 6 on Wayland, built with Quickshell on KWin after Rekta Design";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # v0.7.0; only its source is used, not its flake outputs.
    rekta-design = {
      url = "github:DerDaehne/rekta-design/40ccca119f58944f428042578fee19bfabfe60ae";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      rekta-design,
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      # The flake has no .git inside its build: the commit comes from here.
      versionSuffix = "+${self.shortRev or self.dirtyShortRev or "unknown"}";
      eachSystem = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      # Builds against the importing configuration's nixpkgs, so Quickshell shares Qt with its Plasma.
      overlays.default = final: _prev: {
        rekta-shell = final.callPackage ./nix/with-version.nix {
          rekta-shell = final.callPackage ./nix/package.nix { };
          suffix = versionSuffix;
        };
      };

      # Opt-in: importing either module changes nothing until programs.rekta-shell.enable is set.
      nixosModules.default =
        { pkgs, ... }:
        {
          imports = [ ./nix/nixos-module.nix ];
          programs.rekta-shell.versionSuffix = nixpkgs.lib.mkDefault versionSuffix;
          programs.rekta-shell.plymouth.package =
            nixpkgs.lib.mkDefault
              self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-plymouth;
        };
      homeManagerModules.default = {
        imports = [ ./nix/home-module.nix ];
        programs.rekta-shell.versionSuffix = nixpkgs.lib.mkDefault versionSuffix;
      };

      packages = eachSystem (pkgs: {
        rekta-shell-unversioned = pkgs.callPackage ./nix/package.nix { };
        rekta-shell = pkgs.callPackage ./nix/with-version.nix {
          rekta-shell = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-shell-unversioned;
          suffix = versionSuffix;
        };
        default = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-shell;
        rekta-design-dist = pkgs.callPackage ./nix/rekta-design-dist.nix { src = rekta-design; };
        # Data only: the wallpapers in KDE's format; the shell package does not contain them, the modules install them.
        rekta-backgrounds = pkgs.callPackage ./nix/backgrounds.nix { };
        # Data only: Figtree as Rekta pins it, the shell's typeface; the modules install it.
        rekta-figtree = pkgs.callPackage ./nix/figtree.nix { };
        # Data only: the checked-in Plymouth themes where NixOS finds them, and Rekta's Figtree Regular for Plymouth's own text.
        rekta-plymouth = pkgs.callPackage ./nix/plymouth.nix {
          font = "${rekta-design}/core/fonts/figtree-400.ttf";
          licence = "${rekta-design}/core/fonts/OFL.txt";
        };
        # The Plymouth themes rekta and rekta-light, written from the tokens; plymouth/ holds them checked in.
        plymouth-themes = pkgs.callPackage ./nix/plymouth-themes.nix {
          dist = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-design-dist;
          font = "${rekta-design}/core/fonts/figtree-300.ttf";
        };
        # The sound theme rekta, written from the tokens; sounds/ holds it checked in.
        sounds = pkgs.callPackage ./nix/sounds.nix {
          dist = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-design-dist;
        };
        # The QML tests once more, keeping the contact sheets they render; never part of the flake check.
        contact-sheets = self.checks.${pkgs.stdenv.hostPlatform.system}.qml-tests.override {
          contactSheets = true;
        };
      });

      apps = eachSystem (
        pkgs:
        let
          rekta-shell = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-shell;
          fedora-vm = pkgs.callPackage ./nix/fedora-vm.nix {
            sourceIso = pkgs.callPackage ./nix/fedora-source-iso.nix { };
          };
          app = drv: {
            type = "app";
            program = pkgs.lib.getExe drv;
          };
        in
        {
          tokens = app (
            pkgs.callPackage ./nix/tokens-app.nix {
              dist = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-design-dist;
              plymouth-themes = self.packages.${pkgs.stdenv.hostPlatform.system}.plymouth-themes;
              sounds = self.packages.${pkgs.stdenv.hostPlatform.system}.sounds;
            }
          );
          plymouth-shot = app (pkgs.callPackage ./nix/plymouth-shot.nix { });
          nested = app (
            pkgs.callPackage ./nix/nested.nix {
              inherit rekta-shell;
              inherit (self.packages.${pkgs.stdenv.hostPlatform.system}) rekta-backgrounds;
            }
          );
          nested-shot = app (pkgs.callPackage ./nix/nested-shot.nix { });
        }
        // pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
          vm = app (
            pkgs.callPackage ./nix/run-test-vm.nix {
              vm = self.nixosConfigurations.test-vm.config.system.build.vm;
            }
          );
          # Screendumps of the boot splash in small VMs; never built by the flake check, like the VMs above.
          boot-vm = app (
            pkgs.callPackage ./nix/run-boot-vm.nix {
              vms = nixpkgs.lib.genAttrs [ "spinner" "rekta" "rekta-light" "missing" ] (
                name: self.nixosConfigurations."boot-vm-${name}".config.system.build.vm
              );
            }
          );
          fedora-vm = app fedora-vm;
          fedora-boot-proof = app (
            pkgs.callPackage ./nix/run-fedora-boot-proof.nix { fedoraVm = fedora-vm; }
          );
        }
      );

      devShells = eachSystem (pkgs: {
        default = pkgs.mkShell {
          packages = [
            pkgs.quickshell
            pkgs.kdePackages.qtdeclarative
            (pkgs.callPackage ./nix/qmllint.nix {
              rekta-shell = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-shell;
            })
            pkgs.nodejs
            pkgs.gitleaks
            pkgs.jq
            pkgs.nixfmt
          ];
        };
      });

      checks = eachSystem (pkgs: import ./nix/checks.nix { inherit pkgs self; });

      nixosConfigurations = {
        test-vm = nixpkgs.lib.nixosSystem { modules = [ ./nix/test-vm.nix ]; };
      }
      //
        nixpkgs.lib.genAttrs
          [
            "boot-vm-spinner"
            "boot-vm-rekta"
            "boot-vm-rekta-light"
            "boot-vm-missing"
          ]
          (
            name:
            nixpkgs.lib.nixosSystem {
              modules = [
                self.nixosModules.default
                ./nix/boot-vm.nix
                { bootVm.splash = nixpkgs.lib.removePrefix "boot-vm-" name; }
              ];
            }
          );

      formatter = eachSystem (pkgs: pkgs.nixfmt-tree);
    };
}
