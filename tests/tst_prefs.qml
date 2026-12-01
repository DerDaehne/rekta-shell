import QtQuick
import QtTest
import Rekta

TestCase {
    name: "Prefs"

    // What the platform said before any test set the system source by hand.
    property bool systemContrastAtStart

    Component.onCompleted: systemContrastAtStart = Prefs.systemMoreContrast

    function cleanup() {
        Prefs.theme = "system";
        Prefs.ground = "normal";
        Prefs.density = "auto";
        Prefs.motion = "system";
        Prefs.contrast = "system";
        Prefs.transparency = "system";
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        Prefs.systemReducedMotion = false;
        Prefs.systemMoreContrast = false;
        Prefs.systemReducedTransparency = false;
        Prefs.systemHasTouch = false;
    }

    function test_theme_follows_the_system_live() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(Tokens.theme, "dark");
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        compare(Tokens.theme, "light");
    }

    function test_a_theme_override_wins_over_the_system() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        Prefs.theme = "light";
        compare(Tokens.theme, "light");
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        Prefs.theme = "dark";
        compare(Tokens.theme, "dark");
    }

    function test_the_ground_is_normal_until_the_person_chooses_black_and_no_system_source_asks_for_it() {
        compare(Tokens.ground, "normal");
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        Prefs.systemMoreContrast = true;
        Prefs.systemReducedTransparency = true;
        compare(Tokens.ground, "normal");
        verify(!Prefs.black);
    }

    function test_the_accent_is_ink_until_the_settings_name_one_as_on_the_lock_screen() {
        compare(Prefs.accent, "ink");
        compare(Tokens.accentPairs, null);
        verify(Qt.colorEqual(Tokens.color.accent, Tokens.accents.ink.light.accent));
    }

    function test_the_theme_is_never_dusk_until_the_settings_name_it_as_on_the_lock_screen() {
        compare(Prefs.theme, "system");
        verify(!Tokens.dusk);
        compare(Tokens.color, Tokens.light);
    }

    function test_dusk_shows_the_variant_the_system_picks_and_its_dark_one_counts_as_dark() {
        Prefs.theme = "dusk";
        verify(Tokens.dusk);
        compare(Prefs.resolvedTheme, "light");
        compare(Tokens.theme, "light");
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(Prefs.resolvedTheme, "dark");
        compare(Tokens.theme, "dark");
        Prefs.ground = "black";
        verify(Prefs.black, "the black ground lies under dusk's dark variant");
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        verify(!Prefs.black, "and waits under its light one");
        Prefs.theme = "system";
        verify(!Tokens.dusk);
    }

    function test_the_black_ground_puts_the_dark_theme_on_black_and_back() {
        Prefs.theme = "dark";
        Prefs.ground = "black";
        compare(Tokens.ground, "black");
        verify(Prefs.black);
        verify(Qt.colorEqual(Tokens.color.bg, "#000000"));
        Prefs.ground = "normal";
        verify(!Prefs.black);
        verify(!Qt.colorEqual(Tokens.color.bg, "#000000"));
    }

    function test_the_light_theme_keeps_its_own_ground_under_the_black_choice() {
        Prefs.theme = "light";
        Prefs.ground = "black";
        verify(!Prefs.black);
        compare(Tokens.color, Tokens.light);
    }

    function test_the_black_choice_holds_under_a_system_that_is_dark_and_waits_while_it_is_light() {
        Prefs.ground = "black";
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        verify(!Prefs.black);
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        verify(Prefs.black);
        compare(Tokens.color, Tokens.black);
    }

    function test_more_contrast_on_the_black_ground_takes_the_black_contrast_set() {
        Prefs.theme = "dark";
        Prefs.ground = "black";
        Prefs.contrast = "more";
        compare(Tokens.color, Tokens.blackContrast);
        Prefs.contrast = "normal";
        compare(Tokens.color, Tokens.black);
    }

    function test_reduced_motion_follows_the_system_live() {
        Prefs.systemReducedMotion = true;
        verify(Tokens.reducedMotion);
        compare(Tokens.durationShort, 0);
        Prefs.systemReducedMotion = false;
        verify(!Tokens.reducedMotion);
    }

    function test_motion_on_and_off_win_over_the_system() {
        Prefs.systemReducedMotion = true;
        Prefs.motion = "on";
        verify(!Tokens.reducedMotion);
        Prefs.systemReducedMotion = false;
        Prefs.motion = "off";
        verify(Tokens.reducedMotion);
    }

    function test_the_system_contrast_comes_from_the_platform_accessibility_hints() {
        const preference = Application.styleHints.accessibility.contrastPreference;
        compare(typeof preference, "number");
        compare(systemContrastAtStart, preference === Qt.ContrastPreference.HighContrast);
    }

    function test_contrast_follows_the_system_live() {
        Prefs.systemMoreContrast = true;
        verify(Tokens.moreContrast);
        verify(Tokens.color === Tokens.lightContrast);
        Prefs.systemMoreContrast = false;
        verify(!Tokens.moreContrast);
        verify(Tokens.color === Tokens.light);
    }

    function test_contrast_more_and_normal_win_over_the_system() {
        Prefs.systemMoreContrast = false;
        Prefs.contrast = "more";
        verify(Tokens.moreContrast);
        Prefs.systemMoreContrast = true;
        Prefs.contrast = "normal";
        verify(!Tokens.moreContrast);
    }

    function test_a_contrast_that_is_none_of_the_two_follows_the_system() {
        Prefs.contrast = "high";
        verify(!Tokens.moreContrast);
        Prefs.systemMoreContrast = true;
        verify(Tokens.moreContrast);
    }

    // Each of the four colour sets the shell can be in: light, dark, and each with more contrast.
    function forEachColourSet(check: var) {
        for (const theme of ["light", "dark"]) {
            for (const contrast of ["normal", "more"]) {
                Prefs.theme = theme;
                Prefs.contrast = contrast;
                check(`${theme}, ${contrast} contrast`);
            }
        }
    }

    function test_less_transparency_makes_glass_the_ground_in_every_colour_set() {
        Prefs.transparency = "reduce";
        verify(Tokens.reducedTransparency);
        forEachColourSet(set => verify(Qt.colorEqual(Tokens.color.glass, Tokens.color.bg), set));
    }

    // Rekta's glass is #ffffffd1 or #0e0e12d1; the contrast sets' glass is already their ground.
    function test_normal_transparency_keeps_glass_translucent_where_its_set_has_it() {
        Prefs.transparency = "normal";
        verify(!Tokens.reducedTransparency);
        forEachColourSet(set => fuzzyCompare(Tokens.color.glass.a, Tokens.moreContrast ? 1 : 0xd1 / 255, 0.002, set));
    }

    function test_transparency_follows_the_system_live() {
        Prefs.systemReducedTransparency = true;
        verify(Tokens.reducedTransparency);
        verify(Qt.colorEqual(Tokens.color.glass, Tokens.color.bg));
        Prefs.systemReducedTransparency = false;
        verify(!Tokens.reducedTransparency);
        fuzzyCompare(Tokens.color.glass.a, 0xd1 / 255, 0.002);
    }

    function test_transparency_reduce_and_normal_win_over_the_system() {
        Prefs.transparency = "reduce";
        verify(Tokens.reducedTransparency);
        Prefs.systemReducedTransparency = true;
        Prefs.transparency = "normal";
        verify(!Tokens.reducedTransparency);
    }

    function test_a_transparency_that_is_none_of_the_two_follows_the_system() {
        Prefs.transparency = "less";
        verify(!Tokens.reducedTransparency);
        Prefs.systemReducedTransparency = true;
        verify(Tokens.reducedTransparency);
    }

    function test_density_is_compact_for_a_fine_pointer_and_comfortable_for_touch() {
        compare(Tokens.density, "compact");
        Prefs.systemHasTouch = true;
        compare(Tokens.density, "comfortable");
    }

    function test_a_density_override_wins_over_the_pointer() {
        Prefs.systemHasTouch = true;
        Prefs.density = "compact";
        compare(Tokens.density, "compact");
        Prefs.systemHasTouch = false;
        Prefs.density = "comfortable";
        compare(Tokens.density, "comfortable");
    }

    function test_a_density_that_is_none_of_the_two_counts_as_automatic() {
        Prefs.density = "huge";
        compare(Tokens.density, "compact");
        Prefs.systemHasTouch = true;
        compare(Tokens.density, "comfortable");
    }

    function test_a_place_is_sideways_from_the_breakpoint_on_and_above_the_short_height() {
        compare(Prefs.sizeClass(Tokens.bpSidewaysScrollMin - 1, 900), "compact");
        compare(Prefs.sizeClass(Tokens.bpSidewaysScrollMin, 900), "sideways");
        compare(Prefs.sizeClass(1200, Tokens.bpShortHeight), "compact");
        compare(Prefs.sizeClass(1200, Tokens.bpShortHeight + 1), "sideways");
    }

    function test_there_is_no_start_tempo_to_prefer() {
        verify(!("startPace" in Prefs));
        verify(!("startTempo" in Prefs));
    }
}
