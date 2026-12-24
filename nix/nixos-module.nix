{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.rekta-shell;
  shared = import ./shell-options.nix { inherit lib; };
  plymouth = cfg.plymouth;
  # Unset ones stay out, as in shared.defaultsOf.
  tilingDefaults = lib.filterAttrs (_: value: value != null) {
    tilingWide = cfg.tiling.wide;
    tilingTall = cfg.tiling.tall;
    tilingGap = cfg.tiling.gap;
  };
  tilingChoice =
    values: description:
    lib.mkOption {
      type = lib.types.nullOr (lib.types.enum values);
      default = null;
      description = "${description} The default that a choice in the user's ~/.config/rekta-shell/settings.json overrides; the same key in tiling.settings or in the user's own ~/.config/kwinrc wins over it.";
    };
in
{
  imports = shared.removed;

  options.programs.rekta-shell = {
    enable = lib.mkEnableOption "the rekta session: Plasma's services with rekta-shell in place of plasmashell";

    package = lib.mkOption {
      type = lib.types.package;
      # Built with this system's nixpkgs, so Quickshell shares Qt with its Plasma.
      default = pkgs.callPackage ./with-version.nix {
        rekta-shell = pkgs.callPackage ./package.nix {
          defaults = shared.defaultsOf cfg // tilingDefaults;
          tiling = if cfg.tiling.enable then cfg.tiling.settings else null;
        };
        suffix = cfg.versionSuffix;
      };
      defaultText = lib.literalExpression "rekta-shell built with this system's pkgs";
      description = "The rekta-shell package; it carries the session, its user units and the plasmashell drop-in.";
    };

    tiling = {
      enable = lib.mkEnableOption "tiling in the rekta session with the KWin script Krohnkite; the Plasma session stays as it is, and krohnkiteEnabled=false under [Plugins] in a user's own ~/.config/kwinrc turns it off again. It takes effect with the default package once the module is enabled";

      wide =
        tilingChoice
          [
            "left"
            "columns"
            "free"
          ]
          "How windows tile on a screen wider than high: \"left\" (one large on the left, the others stacked beside it), \"columns\" (all side by side, equally wide) or \"free\" (they float). null is \"left\".";

      tall =
        tilingChoice
          [
            "top"
            "halves"
            "free"
          ]
          "How windows tile on a screen higher than wide: \"top\" (one large at the top, the others below it), \"halves\" (each new window halves the space of the last) or \"free\" (they float). null is \"top\".";

      gap = tilingChoice [
        "none"
        "narrow"
        "wide"
      ] "The gap between tiled windows and around them. null is \"none\".";

      settings = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.oneOf [
            lib.types.bool
            lib.types.int
            lib.types.float
            lib.types.str
          ]
        );
        default = { };
        example = {
          screenGapBetween = 4;
        };
        description = "Krohnkite's own settings, the keys of [Script-krohnkite] in kwinrc, such as gaps or the layout of an output, in the rekta session alone; Krohnkite's contents/config/main.xml lists them. A key in the user's own ~/.config/kwinrc wins. Empty keeps Krohnkite's defaults, which leave no gap.";
      };
    };

    plymouth = {
      enable = lib.mkEnableOption "the boot splash of rekta-shell: the firmware's logo, the word rekta and a large line. It does not need the rekta session. It sets boot.plymouth.enable, theme, themePackages and font as defaults, so a setting of your own wins; turn it off to return to the system's own splash";

      theme = lib.mkOption {
        type = lib.types.enum [
          "dark"
          "light"
        ];
        default = "dark";
        description = "The colours of the boot splash, dark or light; with the firmware's logo shown the ground is black in both. It works once plymouth.enable is set.";
      };

      package = lib.mkOption {
        type = lib.types.package;
        internal = true;
        description = "The boot splash's themes and its font; the flake sets it.";
      };
    };
  }
  // shared.options;

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = config.services.desktopManager.plasma6.enable;
          message = "programs.rekta-shell runs on Plasma's services; enable services.desktopManager.plasma6 too.";
        }
      ]
      ++ shared.assertionsOf cfg;

      fonts.packages = lib.optionals cfg.installFont [
        (pkgs.callPackage ./figtree.nix { })
      ];

      services.displayManager.sessionPackages = [ cfg.package ];
      systemd.packages = [ cfg.package ];
      # On the system's XDG data path, so the desktop entries the package brings are found, and the picture of the ground
      # "sky" with them, which Plasma's wallpaper picker lists too.
      environment.systemPackages = [
        cfg.package
        (pkgs.callPackage ./backgrounds.nix { })
      ]
      ++ lib.optional cfg.tiling.enable pkgs.kdePackages.krohnkite;
      environment.pathsToLink = [
        "/share/sounds"
        "/share/wallpapers"
      ];
    })

    (lib.mkIf plymouth.enable {
      warnings =
        lib.optional (config.boot.initrd.luks.devices != { })
          "programs.rekta-shell.plymouth is on and boot.initrd.luks.devices is not empty: the rekta boot splash shows no passphrase field yet, so the prompt looks like a hang; Escape shows it, and turning programs.rekta-shell.plymouth.enable off goes back.";

      boot.plymouth = {
        enable = lib.mkDefault true;
        theme = lib.mkDefault (if plymouth.theme == "light" then "rekta-light" else "rekta");
        themePackages = lib.mkDefault [ plymouth.package ];
        font = lib.mkDefault "${plymouth.package}/share/rekta-plymouth/figtree-400.ttf";
      };
    })
  ];
}
