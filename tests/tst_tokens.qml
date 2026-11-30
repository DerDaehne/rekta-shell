import QtQuick
import QtTest
import Rekta

TestCase {
    name: "Tokens"

    readonly property var colourSets: ["light", "dark", "lightContrast", "darkContrast", "black", "blackContrast", "duskLight", "duskDark", "duskLightContrast", "duskDarkContrast", "duskBlack", "duskBlackContrast"]

    function cleanup() {
        Tokens.theme = "light";
        Tokens.moreContrast = false;
        Tokens.ground = "normal";
        Tokens.light.accent = Tokens.accents.ink.light.accent;
        Tokens.density = "compact";
        Tokens.reducedMotion = false;
    }

    function test_fluid_size_clamps_to_min_and_max_and_interpolates_between() {
        const size = { min: 10, max: 20, viewport: 0.01 };
        compare(Tokens.fluid(size, 500), 10);
        compare(Tokens.fluid(size, 1500), 15);
        compare(Tokens.fluid(size, 3000), 20);
    }

    function test_fluid_keeps_a_fixed_size() {
        compare(Tokens.fluid(Tokens.fontSizeM, 3000), Tokens.fontSizeM);
    }

    function test_every_font_size_is_fixed_or_clamps_between_its_ends() {
        const names = Object.keys(Tokens).filter(name => name.startsWith("fontSize") && typeof Tokens[name] !== "function");
        verify(names.length > 0);
        for (const name of names) {
            const size = Tokens[name];
            if (typeof size === "number") {
                compare(Tokens.fluid(size, 1e6), size, name);
                continue;
            }
            verify(size.min < size.max, name);
            compare(Tokens.fluid(size, 0), size.min, name);
            compare(Tokens.fluid(size, 1e6), size.max, name);
        }
    }

    function test_reduced_motion_sets_every_motion_duration_to_zero() {
        for (const name of Tokens.motionDurations)
            verify(Tokens[name] > 0, name);
        Tokens.reducedMotion = true;
        for (const name of Tokens.motionDurations)
            compare(Tokens[name], 0, name);
    }

    function test_reduced_motion_keeps_timing_durations() {
        const before = Tokens.timingDurations.map(name => Tokens[name]);
        Tokens.reducedMotion = true;
        compare(Tokens.timingDurations.map(name => Tokens[name]), before);
        verify(before.every(ms => ms > 0));
    }

    function test_theme_switches_the_colour_set() {
        compare(Tokens.color, Tokens.light);
        Tokens.theme = "dark";
        compare(Tokens.color, Tokens.dark);
        verify(Tokens.color.bg !== Tokens.light.bg);
    }

    function test_more_contrast_switches_each_theme_to_its_contrast_set() {
        Tokens.moreContrast = true;
        compare(Tokens.color, Tokens.lightContrast);
        Tokens.theme = "dark";
        compare(Tokens.color, Tokens.darkContrast);
        verify(!Qt.colorEqual(Tokens.darkContrast.textContrastMedium, Tokens.dark.textContrastMedium));
    }

    function test_every_named_accent_has_a_pair_for_each_theme_ground_and_contrast_set() {
        const names = Object.keys(Tokens.accents);
        verify(names.includes("ink"));
        for (const name of names) {
            for (const set of colourSets) {
                const pair = Tokens.accents[name][set];
                verify(/^#[0-9a-f]{6}$/.test(pair.accent) && /^#[0-9a-f]{6}$/.test(pair.textOnAccent), `${name} ${set}`);
            }
        }
        verify(Qt.colorEqual(Tokens.accents.ink.light.accent, Tokens.light.accent), "ink is the themes' own accent");
    }

    function test_the_black_ground_puts_the_dark_theme_on_its_own_colours_and_leaves_the_light_theme_alone() {
        Tokens.ground = "black";
        compare(Tokens.color, Tokens.light, "the light theme keeps its own ground");
        Tokens.theme = "dark";
        compare(Tokens.color, Tokens.black);
        verify(!Qt.colorEqual(Tokens.color.bg, Tokens.dark.bg));
        verify(Qt.colorEqual(Tokens.color.surface, Tokens.dark.surface), "surfaces stay the dark theme's");
        verify(Qt.colorEqual(Tokens.color.glass, Tokens.color.bg), "glass is the ground");
        Tokens.moreContrast = true;
        compare(Tokens.color, Tokens.blackContrast);
        Tokens.ground = "normal";
        compare(Tokens.color, Tokens.darkContrast);
    }

    function test_the_focus_ring_is_the_accent_of_its_theme_and_follows_one_the_product_sets() {
        for (const set of colourSets)
            verify(Qt.colorEqual(Tokens[set].focus, Tokens[set].accent), set);
        Tokens.light.accent = "#1f5fd1";
        verify(Qt.colorEqual(Tokens.light.focus, "#1f5fd1"));
    }

    function test_density_switches_control_and_row_sizes() {
        compare(Tokens.controlHeight, Tokens.compact.controlHeight);
        Tokens.density = "comfortable";
        compare(Tokens.controlHeight, Tokens.comfortable.controlHeight);
        compare(Tokens.rowHeight, Tokens.comfortable.rowHeight);
        verify(Tokens.comfortable.controlHeight > Tokens.compact.controlHeight);
    }

    function test_translucent_colours_keep_their_alpha() {
        compare(Tokens.light.bg.a, 1);
        verify(Tokens.light.hover.a > 0 && Tokens.light.hover.a < 0.5, "hover is a faint overlay");
        verify(Tokens.dark.shading.a > 0.5 && Tokens.dark.shading.a < 1, "shading dims, it does not hide");
    }

    function test_easings_are_qt_bezier_curves_ending_at_one() {
        for (const name of ["easeBase", "easeIn", "easeOut", "easePivotGlide", "dotsEaseArrive"]) {
            const curve = Tokens[name];
            compare(curve.length, 6, name);
            compare(curve[4], 1, name);
            compare(curve[5], 1, name);
        }
    }

    function test_the_typeface_is_the_product_choice() {
        compare(Tokens.fontSans, "Atkinson Hyperlegible Next");
    }

    function test_the_ascent_and_descent_are_those_of_the_typeface() {
        compare(Tokens.fontAscent, 0.984);
        compare(Tokens.fontDescent, 0.316);
    }
}
