# The options both modules offer, so a user's profile and the system build the same package with the same defaults.
{ lib }:
{
  options = {
    versionSuffix = lib.mkOption {
      type = lib.types.str;
      default = "";
      internal = true;
      description = "Build metadata behind the version the package reports, such as +abc1234; the flake sets it to its own commit.";
    };

    installFont = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install Figtree (SIL OFL 1.1, the file Rekta Design pins), the typeface the shell, the lock screen and KWin's QML are set in, once the module is enabled. Turn it off when the configuration provides the typeface itself.";
    };

    background = lib.mkOption {
      type = lib.types.enum [
        "rekta"
        "solid"
        "sky"
        "picture"
      ];
      default = "solid";
      description = "What each monitor shows behind the windows: \"solid\" (the default) is the colour bg alone, \"rekta\" the colour bg with a faint print of tiles in the bottom right corner, \"sky\" a picture of a softly blurred evening sky, from the backgrounds that the enabled module installs, \"picture\" the picture that backgroundPicture names. It takes effect with the default package once the module is enabled, as the default that a \"background\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };

    backgroundPicture = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "The picture each monitor shows with the background \"picture\": an absolute path, which the module hands on as written and never copies into the world-readable store. It covers the screen, cropped about its centre. A file that is missing or holds no picture Qt can read leaves the colour bg. It takes effect with the default package once the module is enabled, as the default that a \"backgroundPicture\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };

    contrast = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.enum [
          "more"
          "normal"
        ]
      );
      default = null;
      description = "Rekta's more contrast: \"more\" takes the contrast colours (every text pair at 7:1, opaque glass) and frames each status tile, \"normal\" keeps the regular colours. Null follows the system's contrast preference where the platform reports one. It takes effect with the default package once the module is enabled, as the default that a \"contrast\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };

    ground = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.enum [
          "normal"
          "black"
        ]
      );
      default = null;
      description = "Rekta's black ground, for OLED screens: \"black\" puts the dark theme on #000000, with glass the ground colour and no blur behind the app bar, the Start or the volume display, \"normal\" keeps the dark theme's own ground. The light theme keeps its own ground either way, and no system setting asks for black. The lock screen stays as it is. Null leaves it normal. It takes effect with the default package once the module is enabled, as the default that a \"ground\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };

    density = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.enum [
          "comfortable"
          "compact"
        ]
      );
      default = null;
      description = "How much room the shell's controls take: \"comfortable\" (larger targets) or \"compact\". Null leaves it automatic: compact for a fine pointer. It takes effect with the default package once the module is enabled, as the default that a \"density\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };

    searchEscape = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.enum [
          "close"
          "back"
        ]
      );
      default = null;
      description = "What Escape does in the Start's search: \"close\" clears the search and closes the Start, \"back\" clears the search and goes back to the place before. Null leaves it at \"close\". It takes effect with the default package once the module is enabled, as the default that a \"searchEscape\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };

    showRecent = lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      description = "Whether the Start shows \"zuletzt\", the files used last, as KDE's activity manager keeps them. False hides the section, and the shell then reads nothing of what was opened. Null leaves it shown. It takes effect with the default package once the module is enabled, as the default that a \"showRecent\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };

    sounds = lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      description = "Whether the shell sounds: a notification that shows a toast, a refusal, the volume set in the side panel. False silences the shell alone; what programs play themselves, such as the volume keys, follows Plasma's sound settings. Null leaves it on. It takes effect with the default package once the module is enabled, as the default that a \"sounds\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };

    skyAccent = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.enum [
          "rose"
          "himmel"
        ]
      );
      default = null;
      description = "The accent that comes with the background \"sky\": the primary button, a selected item and the focus ring take it. \"rose\" is a muted rose, \"himmel\" the sky's cool blue-grey; every other background keeps Rekta's ink. Null leaves it at rose. It takes effect with the default package once the module is enabled, as the default that a \"skyAccent\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };

    theme = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.enum [
          "system"
          "dusk"
        ]
      );
      default = null;
      description = "Rekta's theme: \"dusk\" takes the colours of an evening sky, in its light or its dark variant as Plasma's light or dark colour scheme says; \"system\" is Plasma's light or dark theme itself. Null is \"dusk\" with the background \"sky\", which brings it, and \"system\" with every other. The lock screen stays as it is. It takes effect with the default package once the module is enabled, as the default that a \"theme\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };

    transparency = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.enum [
          "reduce"
          "normal"
        ]
      );
      default = null;
      description = "Rekta's less transparency: \"reduce\" makes glass the ground colour and blurs nothing behind the app bar, the Start or a shading, \"normal\" keeps glass translucent over a blur. Null follows the system, which on Plasma reports no such preference, so it stays normal. It takes effect with the default package once the module is enabled, as the default that a \"transparency\" in the user's ~/.config/rekta-shell/settings.json overrides.";
    };
  };

  # Options that are gone; setting one stops the build with a word on why.
  removed = [
    (lib.mkRemovedOptionModule [
      "programs"
      "rekta-shell"
      "startTempo"
    ] "The Start always turns at Rekta's pace for a called place; there is no setting.")
  ];

  # A background "picture" without one to show stops the build; only an enabled module asks.
  assertionsOf = cfg: [
    {
      assertion = cfg.background != "picture" || cfg.backgroundPicture != null;
      message = "programs.rekta-shell.background = \"picture\" shows the picture that programs.rekta-shell.backgroundPicture names; set it to the picture's path.";
    }
  ];

  # The settings a module's options hand to the package as its defaults; unset ones stay out.
  defaultsOf =
    cfg:
    {
      inherit (cfg) background;
    }
    // lib.filterAttrs (_: value: value != null) {
      # The picture sky brings its theme dusk unless a theme is set.
      theme = if cfg.theme == null && cfg.background == "sky" then "dusk" else cfg.theme;
      # As written, so a path in the configuration is never copied into the world-readable store.
      backgroundPicture = if cfg.backgroundPicture == null then null else toString cfg.backgroundPicture;
      inherit (cfg)
        contrast
        density
        ground
        searchEscape
        showRecent
        skyAccent
        sounds
        transparency
        ;
    };
}
