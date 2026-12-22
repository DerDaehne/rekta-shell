import QtQuick
import QtTest
import Rekta

TestCase {
    name: "SeeThrough"

    readonly property real slight: Tokens.windowTranslucentSlight
    readonly property real strong: Tokens.windowTranslucentStrong
    readonly property easingCurve base: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
    }

    function cleanup() {
        Prefs.theme = "system";
        Prefs.ground = "normal";
        Prefs.contrast = "system";
        Prefs.transparency = "system";
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        Tokens.reducedMotion = false;
        SeeThrough.shown = {};
    }

    // Each window's place as the rule takes it: active or not, a dialog or popup of another window or not, full screen,
    // kept above all others (a picture in picture too). What it shows at rest: by mode none, inactive and all.
    function test_a_window_at_rest_shows_through_as_rekta_says_for_every_mode_step_and_place_data() {
        const places = [
            { tag: "active window", active: true, dialog: false, fullScreen: false, keptAbove: false, shows: [1, 1, "step"] },
            { tag: "inactive window", active: false, dialog: false, fullScreen: false, keptAbove: false, shows: [1, "step", "step"] },
            { tag: "dialog of the active window", active: true, dialog: true, fullScreen: false, keptAbove: false, shows: [1, 1, 1] },
            { tag: "dialog of an inactive window", active: false, dialog: true, fullScreen: false, keptAbove: false, shows: [1, "step", "step"] },
            { tag: "active window in full screen", active: true, dialog: false, fullScreen: true, keptAbove: false, shows: [1, 1, 1] },
            { tag: "inactive window in full screen", active: false, dialog: false, fullScreen: true, keptAbove: false, shows: [1, 1, 1] },
            { tag: "active window kept above", active: true, dialog: false, fullScreen: false, keptAbove: true, shows: [1, 1, 1] },
            { tag: "inactive window kept above", active: false, dialog: false, fullScreen: false, keptAbove: true, shows: [1, 1, 1] },
            { tag: "dialog of an inactive window kept above", active: false, dialog: true, fullScreen: false, keptAbove: true, shows: [1, 1, 1] }
        ];
        const rows = [];
        for (const place of places) {
            for (const step of [slight, strong])
                rows.push(Object.assign({}, place, { tag: `${place.tag}, step ${step}`, step: step }));
        }
        return rows;
    }

    function test_a_window_at_rest_shows_through_as_rekta_says_for_every_mode_step_and_place(row) {
        const modes = ["none", "inactive", "all"];
        for (let i = 0; i < modes.length; i++) {
            const wanted = row.shows[i] === "step" ? row.step : row.shows[i];
            compare(SeeThrough.opacity(modes[i], row.step, row.active, row.dialog, row.fullScreen, row.keptAbove), wanted, modes[i]);
        }
    }

    function test_a_state_change_runs_from_where_the_window_is_on_ease_base_and_stands_at_its_end_after_duration_short() {
        compare(Tokens.durationShort, 250);
        compare(SeeThrough.along(1, slight, 0, 1 - slight), 1);
        for (const share of [0.25, 0.5, 0.75])
            fuzzyCompare(SeeThrough.along(1, slight, share * 250, 1 - slight), 1 - (1 - slight) * base.valueForProgress(share), 1e-9);
        verify(Math.abs(SeeThrough.along(1, slight, 125, 1 - slight) - (1 + slight) / 2) > 0.01, "not a straight line");
        compare(SeeThrough.along(1, slight, 250, 1 - slight), slight);
        compare(SeeThrough.along(1, slight, 400, 1 - slight), slight);
        const turned = SeeThrough.along(1, slight, 100, 1 - slight);
        const whole = 1 - slight;
        const left = (1 - turned) / whole * 250;
        verify(left > Tokens.durationPress && left < 250, `premise: ${left}`);
        compare(SeeThrough.along(turned, 1, 0, whole), turned, "turned round from where it stands");
        fuzzyCompare(SeeThrough.along(turned, 1, left / 2, whole), turned + (1 - turned) * base.valueForProgress(0.5), 1e-9, "in the share of the time it had gone");
        compare(SeeThrough.along(turned, 1, left, whole), 1);
    }

    function test_under_reduced_motion_a_state_change_stands_at_its_end_at_once() {
        Tokens.reducedMotion = true;
        compare(SeeThrough.along(1, strong, 0, 1 - strong), strong);
        compare(SeeThrough.along(strong, 1, 0, 1 - strong), 1);
    }

    function test_the_steps_are_slight_and_strong_in_words_and_slight_for_any_other_word() {
        compare(SeeThrough.stepOpacity("slight"), 0.9);
        compare(SeeThrough.stepOpacity("strong"), 0.82);
        compare(SeeThrough.stepOpacity("much"), 0.9);
    }

    function test_the_chosen_windows_show_through_while_glass_lets_through() {
        compare(Tokens.color.glass.a < 1, true, "light glass lets through");
        compare(SeeThrough.modeOf("none"), "none");
        compare(SeeThrough.modeOf("inactive"), "inactive");
        compare(SeeThrough.modeOf("all"), "all");
        compare(SeeThrough.modeOf("sometimes"), "none", "a choice that does not exist");
        Prefs.theme = "dark";
        compare(SeeThrough.modeOf("all"), "all", "dark glass lets through too");
        Prefs.theme = "dusk";
        compare(SeeThrough.modeOf("inactive"), "inactive", "dusk's glass too");
    }

    function test_every_window_is_opaque_under_more_contrast_and_the_choice_comes_back_as_it_ends() {
        Prefs.contrast = "more";
        compare(SeeThrough.modeOf("inactive"), "none");
        Prefs.theme = "dark";
        compare(SeeThrough.modeOf("all"), "none");
        Prefs.contrast = "normal";
        compare(SeeThrough.modeOf("all"), "all");
    }

    function test_every_window_is_opaque_under_less_transparency_and_the_choice_comes_back_as_it_ends() {
        Prefs.transparency = "reduce";
        compare(SeeThrough.modeOf("inactive"), "none");
        Prefs.theme = "dusk";
        compare(SeeThrough.modeOf("all"), "none");
        Prefs.transparency = "normal";
        compare(SeeThrough.modeOf("all"), "all");
    }

    function test_every_window_is_opaque_on_the_black_ground_which_a_light_theme_does_not_lie_on() {
        Prefs.ground = "black";
        compare(SeeThrough.modeOf("inactive"), "inactive", "light keeps its own ground");
        Prefs.theme = "dark";
        compare(SeeThrough.modeOf("inactive"), "none");
        Prefs.theme = "dusk";
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(SeeThrough.modeOf("all"), "none", "dusk's dark on black");
        Prefs.ground = "normal";
        compare(SeeThrough.modeOf("all"), "all");
    }

    function test_what_lies_behind_blurs_by_the_glass_passes_and_offset() {
        verify(Geometry.glassBlurPasses >= 1, "a blur needs a pass");
        verify(Geometry.glassBlurOffset > 0);
        compare(SeeThrough.blurPasses, Geometry.glassBlurPasses);
        compare(SeeThrough.blurOffset, Geometry.glassBlurOffset);
    }

    function test_a_window_the_effect_names_shows_as_much_as_it_says_and_any_other_is_opaque() {
        SeeThrough.shown = {
            "{2b0f1f0e-6a52-4d3c-9d2b-7c1e0a4f5e61}": strong
        };
        compare(SeeThrough.shownOf({ internalId: "{2b0f1f0e-6a52-4d3c-9d2b-7c1e0a4f5e61}" }), strong);
        compare(SeeThrough.shownOf({ internalId: "{9a8b7c6d-1e2f-4a3b-8c9d-0e1f2a3b4c5d}" }), 1);
    }
}
