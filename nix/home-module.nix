{
  config,
  lib,
  pkgs,
  ...
}:

# The session itself is system-wide and comes from the NixOS module; this is the place for per-user settings.
let
  cfg = config.programs.rekta-shell;
  shared = import ./shell-options.nix { inherit lib; };
in
{
  imports = shared.removed;

  options.programs.rekta-shell = {
    enable = lib.mkEnableOption "rekta-shell in the user's profile";

    package = lib.mkOption {
      type = lib.types.package;
      # Built with this configuration's nixpkgs, so Quickshell shares Qt with Plasma. The same options and defaults as the
      # NixOS module's, so the profile's rekta-settings, which comes first in PATH, sees the same defaults.json.
      default = pkgs.callPackage ./with-version.nix {
        rekta-shell = pkgs.callPackage ./package.nix { defaults = shared.defaultsOf cfg; };
        suffix = cfg.versionSuffix;
      };
      defaultText = lib.literalExpression "rekta-shell built with this configuration's pkgs";
      description = "The rekta-shell package.";
    };
  }
  // shared.options;

  config = lib.mkIf cfg.enable {
    assertions = shared.assertionsOf cfg;

    # The backgrounds hold the picture of the ground "sky".
    home.packages = [
      cfg.package
      (pkgs.callPackage ./backgrounds.nix { })
    ]
    ++ lib.optionals cfg.installFont [
      pkgs.atkinson-hyperlegible-next
      (pkgs.callPackage ./figtree.nix { })
    ];
    fonts.fontconfig.enable = lib.mkIf cfg.installFont (lib.mkDefault true);
  };
}
