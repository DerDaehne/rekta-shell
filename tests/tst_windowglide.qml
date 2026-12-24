import QtQuick
import QtTest
import Rekta

TestCase {
    name: "WindowGlide"

    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
    }

    function cleanup() {
        Tokens.reducedMotion = false;
    }

    function test_a_box_takes_duration_moderate_with_ease_base_for_its_way() {
        compare(WindowGlide.duration, 400);
        compare(WindowGlide.progress(0, 400), 0);
        fuzzyCompare(WindowGlide.progress(100, 400), easeBase.valueForProgress(0.25), 1e-9);
        verify(WindowGlide.progress(399, 400) < 1);
        compare(WindowGlide.progress(400, 400), 1);
        compare(WindowGlide.progress(900, 400), 1);
    }

    function test_a_box_turned_round_is_on_its_way_for_the_time_it_is_given() {
        fuzzyCompare(WindowGlide.progress(50, 200), easeBase.valueForProgress(0.25), 1e-9);
        verify(WindowGlide.progress(199, 200) < 1);
        compare(WindowGlide.progress(200, 200), 1);
    }

    function test_a_picture_drawn_in_time_fades_in_over_the_last_45_percent_of_the_way() {
        compare(WindowGlide.pictureShown(0, 400, 0), 0);
        compare(WindowGlide.pictureShown(220, 400, 30), 0);
        fuzzyCompare(WindowGlide.pictureShown(265, 400, 30), easeBase.valueForProgress(0.25), 1e-9, "45 of 180 ms");
        verify(WindowGlide.pictureShown(399, 400, 30) < 1);
        compare(WindowGlide.pictureShown(400, 400, 30), 1);
    }

    function test_a_picture_drawn_late_fades_in_as_long_from_then_on() {
        compare(WindowGlide.pictureShown(600, 400, 600), 0);
        fuzzyCompare(WindowGlide.pictureShown(645, 400, 600), easeBase.valueForProgress(0.25), 1e-9, "45 of 180 ms");
        verify(WindowGlide.pictureShown(779, 400, 600) < 1);
        compare(WindowGlide.pictureShown(780, 400, 600), 1);
    }

    function test_a_shorter_way_fades_the_picture_in_over_the_same_share_of_it() {
        compare(WindowGlide.pictureShown(110, 200, 0), 0);
        fuzzyCompare(WindowGlide.pictureShown(155, 200, 0), easeBase.valueForProgress(0.5), 1e-9, "45 of 90 ms");
        compare(WindowGlide.pictureShown(200, 200, 0), 1);
    }

    function test_turned_round_a_box_takes_the_share_of_the_time_that_is_left_but_no_less_than_duration_press() {
        fuzzyCompare(WindowGlide.timeBack(300, 400), 300, 1e-9);
        compare(WindowGlide.timeBack(400, 400), 400);
        compare(WindowGlide.timeBack(10, 400), 100);
        compare(WindowGlide.timeBack(0, 0), 100, "nothing is left of no way");
    }

    function test_the_last_picture_stays_while_neither_side_changes_by_more_than_a_third_data() {
        return [
            { tag: "the same size", to: [900, 600], keeps: true },
            { tag: "a third wider", to: [1200, 600], keeps: true },
            { tag: "more than a third wider", to: [1201, 600], keeps: false },
            { tag: "a third narrower", to: [600, 600], keeps: true },
            { tag: "more than a third narrower", to: [599, 600], keeps: false },
            { tag: "a third higher", to: [900, 800], keeps: true },
            { tag: "more than a third higher", to: [900, 801], keeps: false },
            { tag: "a third lower", to: [900, 400], keeps: true },
            { tag: "more than a third lower", to: [900, 399], keeps: false },
        ];
    }

    function test_the_last_picture_stays_while_neither_side_changes_by_more_than_a_third(data) {
        compare(WindowGlide.keepsPicture(900, 600, data.to[0], data.to[1]), data.keeps);
    }

    function test_box_and_new_picture_together_show_as_much_as_the_window_is_opaque_data() {
        return [
            { tag: "a quarter in", opacity: 0.8, shown: 0.25 },
            { tag: "mostly in", opacity: 0.8, shown: 0.75 },
            { tag: "faint", opacity: 0.3, shown: 0.5 },
        ];
    }

    function test_box_and_new_picture_together_show_as_much_as_the_window_is_opaque(data) {
        const under = WindowGlide.under(data.opacity, data.shown);
        const over = data.opacity * data.shown;
        fuzzyCompare(over + under * (1 - over), data.opacity, 1e-9);
    }

    function test_the_box_of_a_solid_window_stays_solid_until_its_new_picture_is_there() {
        compare(WindowGlide.under(1, 0), 1);
        compare(WindowGlide.under(1, 0.99), 1);
        compare(WindowGlide.under(1, 1), 1);
    }

    function test_the_box_of_a_see_through_window_is_gone_once_its_new_picture_is_there() {
        compare(WindowGlide.under(0.8, 0), 0.8);
        compare(WindowGlide.under(0.8, 1), 0);
    }

    function test_a_box_waits_two_seconds_for_its_program() {
        compare(WindowGlide.programWait, 2000);
    }

    function test_a_new_window_waits_for_the_others_for_0_8_seconds_at_most() {
        compare(WindowGlide.newcomerWait, 800);
    }
}
