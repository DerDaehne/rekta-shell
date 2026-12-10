{
  description = "rekta-shell: a desktop shell for KDE Plasma 6 on Wayland, built with Quickshell on KWin after Rekta Design";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # main after v0.6.0; only its source is used, not its flake outputs.
    rekta-design = {
      url = "github:DerDaehne/rekta-design/535a0d5686615ff799d708d7b3995cfe3f6edb72";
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
      nixosModules.default = {
        imports = [ ./nix/nixos-module.nix ];
        programs.rekta-shell.versionSuffix = nixpkgs.lib.mkDefault versionSuffix;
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
        # Data only: Figtree as Rekta pins it; the modules install it, the shell does not render it yet.
        rekta-figtree = pkgs.callPackage ./nix/figtree.nix { };
        # The QML tests once more, keeping the contact sheets they render; never part of the flake check.
        contact-sheets = self.checks.${pkgs.stdenv.hostPlatform.system}.qml-tests.override {
          contactSheets = true;
        };
      });

      apps = eachSystem (
        pkgs:
        let
          rekta-shell = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-shell;
          app = drv: {
            type = "app";
            program = pkgs.lib.getExe drv;
          };
        in
        {
          tokens = app (
            pkgs.callPackage ./nix/tokens-app.nix {
              dist = self.packages.${pkgs.stdenv.hostPlatform.system}.rekta-design-dist;
            }
          );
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
          fedora-vm = app (
            pkgs.callPackage ./nix/fedora-vm.nix {
              sourceIso = pkgs.callPackage ./nix/fedora-source-iso.nix { };
            }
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

      nixosConfigurations.test-vm = nixpkgs.lib.nixosSystem { modules = [ ./nix/test-vm.nix ]; };

      formatter = eachSystem (pkgs: pkgs.nixfmt-tree);
    };
}
