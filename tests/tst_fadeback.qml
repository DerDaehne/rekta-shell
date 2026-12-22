import QtQuick
import QtTest
import Rekta

TestCase {
    name: "FadeBack"

    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
    readonly property easingCurve easeIn: ({ type: Easing.Bezier, bezierCurve: Tokens.easeIn })
    // Halfway through half a duration-moderate.
    readonly property real halfway: Tokens.durationModerate / 4

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
    }

    function cleanup() {
        Tokens.reducedMotion = false;
    }

    function test_behind_the_start_the_windows_step_back_in_half_a_duration_moderate_with_ease_in() {
        compare(FadeBack.duration, Geometry.startTempo * Tokens.durationModerate);
        compare(FadeBack.progress(0, 1, 0), 0);
        fuzzyCompare(FadeBack.progress(0, 1, halfway), easeIn.valueForProgress(0.5), 1e-9);
        compare(FadeBack.progress(0, 1, Tokens.durationModerate / 2), 1);
    }

    function test_with_ease_in_the_windows_are_three_quarters_of_their_way_back_78_9_ms_into_their_200_and_all_the_way_at_200() {
        fuzzyCompare(FadeBack.stepBackTime(0.75, 0), 78.91, 0.01);
        fuzzyCompare(FadeBack.progress(0, 1, 78.91), 0.75, 1e-3);
        fuzzyCompare(FadeBack.stepBackTime(1, 0), 200, 1e-6);
        fuzzyCompare(FadeBack.stepBackTime(0, 0), 0, 1e-6);
    }

    function test_under_reduced_motion_the_windows_are_three_quarters_back_at_once() {
        Tokens.reducedMotion = true;
        compare(FadeBack.stepBackTime(0.75, 0), 0);
    }

    function test_the_start_s_tempo_is_fixed_and_nothing_can_set_it() {
        verify(!("startTempo" in FadeBack));
    }

    function test_they_come_forward_in_half_a_duration_moderate_with_ease_out() {
        compare(FadeBack.progress(1, 0, 0), 1);
        fuzzyCompare(FadeBack.progress(1, 0, halfway), 1 - easeOut.valueForProgress(0.5), 1e-9);
        compare(FadeBack.progress(1, 0, Tokens.durationModerate / 2), 0);
    }

    function test_the_two_ways_take_different_curves() {
        verify(Math.abs(FadeBack.progress(0, 1, halfway) - (1 - FadeBack.progress(1, 0, halfway))) > 0.05);
    }

    function test_a_change_on_the_way_turns_them_round_from_where_they_are_with_the_curve_of_the_new_way_in_the_share_of_its_time_left() {
        compare(FadeBack.progress(0.4, 0, 0), 0.4);
        fuzzyCompare(FadeBack.progress(0.8, 0, 80), 0.8 * (1 - easeOut.valueForProgress(0.5)), 1e-9, "80 of 0.8 × 200 ms");
        compare(FadeBack.progress(0.8, 0, 160), 0);
        fuzzyCompare(FadeBack.progress(0.4, 1, 60), 0.4 + 0.6 * easeIn.valueForProgress(0.5), 1e-9, "60 of 0.6 × 200 ms");
        compare(FadeBack.progress(0.4, 1, 120), 1);
        verify(FadeBack.progress(0.4, 0, 90) > 0, "duration-press at least");
        compare(FadeBack.progress(0.4, 0, 100), 0);
        fuzzyCompare(FadeBack.leaveProgress(0.8, 0, 160), 0.8 * (1 - easeIn.valueForProgress(0.5)), 1e-9, "the same as the session is left, 160 of 0.8 × 400 ms");
        compare(FadeBack.leaveProgress(0.8, 0, 320), 0);
    }

    function test_turned_round_the_windows_are_three_quarters_back_after_the_rest_of_their_way_to_there_and_at_once_past_it() {
        const wait = FadeBack.stepBackTime(0.75, 0.5);
        verify(wait > 0 && wait < 78.91, `${wait}`);
        fuzzyCompare(FadeBack.progress(0.5, 1, wait), 0.75, 1e-6);
        compare(FadeBack.stepBackTime(0.75, 0.75), 0);
        compare(FadeBack.stepBackTime(0.75, 1), 0);
    }

    function test_they_stay_where_they_arrived() {
        compare(FadeBack.progress(0, 1, 5 * Tokens.durationModerate), 1);
        compare(FadeBack.progress(1, 1, halfway), 1);
    }

    function test_under_reduced_motion_they_are_there_at_once() {
        Tokens.reducedMotion = true;
        compare(FadeBack.progress(0, 1, 0), 1);
        compare(FadeBack.progress(1, 0, 0), 0);
    }

    function test_as_the_session_is_left_they_step_back_in_a_whole_duration_moderate_with_ease_out() {
        compare(FadeBack.leaveProgress(0, 1, 0), 0);
        fuzzyCompare(FadeBack.leaveProgress(0, 1, Tokens.durationModerate / 2), easeOut.valueForProgress(0.5), 1e-9);
        compare(FadeBack.leaveProgress(0, 1, Tokens.durationModerate), 1);
    }

    function test_after_the_session_could_not_be_left_they_come_forward_the_same_way_with_ease_in() {
        fuzzyCompare(FadeBack.leaveProgress(1, 0, Tokens.durationModerate / 2), 1 - easeIn.valueForProgress(0.5), 1e-9);
        compare(FadeBack.leaveProgress(1, 0, Tokens.durationModerate), 0);
        compare(FadeBack.leaveDuration, Tokens.durationModerate);
    }

    function test_under_reduced_motion_they_leave_at_once_too() {
        Tokens.reducedMotion = true;
        compare(FadeBack.leaveProgress(0, 1, 0), 1);
        compare(FadeBack.leaveProgress(1, 0, 0), 0);
    }

    function test_after_login_the_splash_fades_out_in_a_whole_duration_moderate_with_ease_out() {
        compare(FadeBack.splashOpacity(0), 1);
        fuzzyCompare(FadeBack.splashOpacity(Tokens.durationModerate / 2), 1 - easeOut.valueForProgress(0.5), 1e-9);
        compare(FadeBack.splashOpacity(Tokens.durationModerate), 0);
        compare(FadeBack.splashOpacity(5 * Tokens.durationModerate), 0);
    }

    function test_all_the_way_back_a_window_is_86_percent_and_dimmed_to_0_78() {
        compare(FadeBack.scale(0), 1);
        compare(FadeBack.brightness(0), 1);
        fuzzyCompare(FadeBack.scale(1), 0.86, 1e-9);
        fuzzyCompare(FadeBack.brightness(1), 0.78, 1e-9);
        fuzzyCompare(FadeBack.scale(0.5), 0.93, 1e-9);
        fuzzyCompare(FadeBack.brightness(0.5), 0.89, 1e-9);
    }
}
