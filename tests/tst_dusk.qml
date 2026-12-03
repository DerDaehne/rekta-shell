import QtQuick
import QtTest
import Rekta
import Settings

TestCase {
    name: "Dusk"

    // colour.md:215–220: the neutrals of each variant, and the two text steps more contrast raises.
    readonly property var duskLight: ({
            bg: "#f5f9fc",
            surface: "#e4ecf2",
            surface2: "#d7e1e9",
            textPrimary: "#10181c",
            textContrastHigh: "#475157",
            textContrastMedium: "#5a666c",
            textContrastLow: "#c7d3dc"
        })
    readonly property var duskDark: ({
            bg: "#0e1a21",
            surface: "#1d292f",
            surface2: "#273238",
            textPrimary: "#faefef",
            textContrastHigh: "#bdadac",
            textContrastMedium: "#a08e8e",
            textContrastLow: "#3f484e"
        })
    // What dusk takes from the theme below (colour.md:222–225), and the content fills, which more contrast makes plain
    // (colour.md:152–154, :234–238).
    readonly property list<string> fromBelow: ["statusInfoFull", "statusInfoSoft", "statusInfoTile", "statusSuccessFull", "statusSuccessSoft", "statusSuccessTile", "statusWarningFull", "statusWarningSoft", "statusWarningTile", "statusErrorFull", "statusErrorSoft", "statusErrorTile", "hover", "disabled"]
    readonly property list<string> contentFills: ["contentTeal", "contentSteel", "contentViolet", "contentPlum", "contentRose"]

    // The settings as the shell reads them, bound as shell.qml binds them.
    Layers {
        id: settings
    }

    function init() {
        Prefs.theme = Qt.binding(() => settings.theme);
        Prefs.accent = Qt.binding(() => settings.accent);
    }

    function cleanup() {
        settings.userText = "";
        settings.defaultsText = "";
        Prefs.theme = "system";
        Prefs.accent = "ink";
        Prefs.ground = "normal";
        Prefs.contrast = "system";
        Prefs.transparency = "system";
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
    }

    function setTo(text: string) {
        settings.userText = `{"version":1,${text}}`;
    }

    function verifyColours(colours: var, wanted: var, why: string) {
        for (const name of Object.keys(wanted))
            verify(Qt.colorEqual(colours[name], wanted[name]), `${why}: ${name} is ${colours[name]}, wanted ${wanted[name]}`);
    }

    function test_dusk_under_a_light_system_shows_its_light_variant_and_under_a_dark_one_its_dark_variant_live() {
        setTo('"theme":"dusk"');
        compare(Prefs.theme, "dusk");
        compare(Tokens.color, Tokens.duskLight);
        verifyColours(Tokens.color, duskLight, "light system");
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(Tokens.color, Tokens.duskDark);
        verifyColours(Tokens.color, duskDark, "dark system");
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        compare(Tokens.color, Tokens.duskLight, "back to light at once");
    }

    function test_without_dusk_in_the_settings_the_system_theme_shows() {
        compare(Prefs.theme, "system");
        compare(Tokens.color, Tokens.light);
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(Tokens.color, Tokens.dark);
        setTo('"theme":"dusk"');
        compare(Tokens.color, Tokens.duskDark);
        setTo('"theme":"system"');
        compare(Tokens.color, Tokens.dark, "system again at once");
    }

    function test_a_theme_the_settings_name_other_than_dusk_follows_the_system_as_plasma_alone_sets_light_and_dark() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        for (const name of ["light", "dark", "dämmerung", "__proto__", "constructor", ""]) {
            setTo(`"theme":"${name}"`);
            compare(Prefs.theme, "system", name);
            compare(Tokens.color, Tokens.dark, name);
        }
        settings.userText = '{"version":1,"theme":true}';
        compare(Prefs.theme, "system", "a value of another type");
    }

    function test_dusk_keeps_status_tiles_content_fills_hover_and_disabled_of_the_theme_below_and_plain_fills_under_more_contrast() {
        setTo('"theme":"dusk"');
        const cases = [["light", Qt.ColorScheme.Light, "normal", "normal"], ["dark", Qt.ColorScheme.Dark, "normal", "normal"], ["lightContrast", Qt.ColorScheme.Light, "normal", "more"], ["darkContrast", Qt.ColorScheme.Dark, "normal", "more"], ["black", Qt.ColorScheme.Dark, "black", "normal"], ["blackContrast", Qt.ColorScheme.Dark, "black", "more"]];
        for (const [below, scheme, ground, contrast] of cases) {
            Prefs.systemColorScheme = scheme;
            Prefs.ground = ground;
            Prefs.contrast = contrast;
            verify(Tokens.color !== Tokens[below], `${below}: dusk shows its own set`);
            for (const name of fromBelow)
                verify(Qt.colorEqual(Tokens.color[name], Tokens[below][name]), `${below}: ${name} is ${Tokens.color[name]}, the theme below has ${Tokens[below][name]}`);
            for (const name of contentFills) {
                const fill = contrast === "more" ? Tokens.color.surface : Tokens[below][name];
                verify(Qt.colorEqual(Tokens.color[name], fill), `${below}: ${name} is ${Tokens.color[name]}, wanted ${fill}`);
            }
        }
    }

    function test_more_contrast_raises_dusks_two_text_steps_in_both_variants() {
        setTo('"theme":"dusk"');
        Prefs.contrast = "more";
        compare(Tokens.color, Tokens.duskLightContrast);
        verifyColours(Tokens.color, {
            bg: duskLight.bg,
            textContrastHigh: "#3a444a",
            textContrastMedium: "#444f56"
        }, "light, more contrast");
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(Tokens.color, Tokens.duskDarkContrast);
        verifyColours(Tokens.color, {
            bg: duskDark.bg,
            textContrastHigh: "#d2c1c1",
            textContrastMedium: "#c0aead"
        }, "dark, more contrast");
        verify(Qt.colorEqual(Tokens.color.glass, Tokens.color.bg), "glass is opaque under more contrast");
    }

    function test_less_transparency_makes_dusks_glass_its_ground_in_both_variants() {
        setTo('"theme":"dusk"');
        verify(!Qt.colorEqual(Tokens.color.glass, Tokens.color.bg), "glass is translucent first");
        Prefs.transparency = "reduce";
        verify(Qt.colorEqual(Tokens.color.glass, duskLight.bg));
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        verify(Qt.colorEqual(Tokens.color.glass, duskDark.bg));
    }

    function test_the_black_ground_lies_under_dusks_dark_variant_and_its_light_variant_keeps_its_own() {
        setTo('"theme":"dusk"');
        Prefs.ground = "black";
        compare(Tokens.color, Tokens.duskLight, "the light variant keeps its ground");
        verify(!Prefs.black);
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(Tokens.color, Tokens.duskBlack);
        verify(Prefs.black);
        verifyColours(Tokens.color, {
            bg: "#000000",
            glass: "#000000",
            surface: duskDark.surface,
            textPrimary: duskDark.textPrimary
        }, "dusk on black");
        Prefs.contrast = "more";
        compare(Tokens.color, Tokens.duskBlackContrast);
        verifyColours(Tokens.color, {
            bg: "#000000",
            textContrastHigh: "#d2c1c1"
        }, "dusk on black, more contrast");
    }

    function test_under_dusk_ink_is_dusks_ink_and_the_accents_of_sky_take_the_light_or_the_dark_pair() {
        setTo('"theme":"dusk"');
        verifyColours(Tokens.color, {
            accent: duskLight.textPrimary,
            textOnAccent: duskLight.bg,
            focus: duskLight.textPrimary
        }, "ink, light");
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        verifyColours(Tokens.color, {
            accent: duskDark.textPrimary,
            textOnAccent: duskDark.bg,
            focus: duskDark.textPrimary
        }, "ink, dark");
        setTo('"theme":"dusk","background":"sky"');
        verifyColours(Tokens.color, {
            accent: "#bb9390",
            textOnAccent: "#1b1916",
            focus: "#bb9390"
        }, "rose, dark");
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        verifyColours(Tokens.color, {
            accent: "#714d4b",
            textOnAccent: "#faf8f4"
        }, "rose, light");
        setTo('"theme":"dusk","background":"sky","skyAccent":"himmel"');
        verifyColours(Tokens.color, {
            accent: "#7b8892",
            textOnAccent: "#1f1a14"
        }, "himmel, light");
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        verifyColours(Tokens.color, {
            accent: "#97a5af",
            textOnAccent: "#1b1916"
        }, "himmel, dark");
    }

    function test_dusk_from_the_nix_defaults_shows_until_the_users_file_names_another_theme() {
        settings.defaultsText = '{"background":"sky","theme":"dusk"}';
        compare(Tokens.color, Tokens.duskLight);
        setTo('"background":"solid"');
        compare(Tokens.color, Tokens.duskLight, "another ground keeps the theme");
        setTo('"theme":"system"');
        compare(Tokens.color, Tokens.light);
    }
}
