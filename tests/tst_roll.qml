pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "Frames.js" as Frames

TestCase {
    id: testCase

    name: "Roll"
    // Objects created inside an invisible test case are never rendered.
    visible: true
    when: windowShown
    width: 400
    height: 200

    Component {
        id: textComponent

        Facts {
            id: text

            property alias roll: rolling

            x: 20
            y: 20
            font.pixelSize: 40
            font.features: Typeface.tabular
            color: rolling.running ? "transparent" : rolling.ink

            Roll {
                id: rolling

                objectName: "roll"
                ink: "black"
            }
        }
    }

    Component {
        id: clockComponent

        AppBarClock {
            locale: Qt.locale("de_DE")
            now: new Date(2026, 9, 20, 14, 39)
        }
    }

    Component {
        id: windowComponent

        Window {
            width: 100
            height: 100

            Facts {
                property alias roll: windowRoll

                objectName: "inside"
                text: "14:39"

                Roll {
                    id: windowRoll

                    ink: "black"
                }
            }
        }
    }

    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var text

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "on";
        text = createTemporaryObject(textComponent, testCase, { text: "14:39" });
        waitForRendering(text);
    }

    function cleanup() {
        Prefs.motion = "system";
    }

    function pieces(roll: var, name: string): var {
        return Array.from(roll.children).filter(item => item.objectName === name);
    }

    function words(roll: var, name: string, part: string): var {
        return pieces(roll, name).map(item => findChild(item, part).text);
    }

    function test_only_the_digits_that_changed_roll_and_the_others_stand() {
        text.text = "14:40";
        verify(text.roll.running);
        compare(words(text.roll, "standing", "now"), ["14:"]);
        compare(words(text.roll, "rolling", "now"), ["4", "0"]);
        compare(words(text.roll, "rolling", "old"), ["3", "9"]);
    }

    function test_the_digits_are_told_apart_from_the_end_so_a_new_hour_digit_comes_in_alone() {
        text.text = "9:59";
        findChild(text.roll, "run").complete();
        text.text = "10:59";
        compare(words(text.roll, "standing", "now"), [":59"]);
        compare(words(text.roll, "rolling", "now"), ["1", "0"]);
        compare(words(text.roll, "rolling", "old"), ["", "9"]);
    }

    // A frame's picture of the roll: how far the digit that changed is, the old and the new one, and whatever must not move.
    function snapshot(): var {
        const [rolling] = pieces(text.roll, "rolling");
        const [standing] = pieces(text.roll, "standing");
        if (!rolling)
            return null;
        const now = findChild(rolling, "now"), old = findChild(rolling, "old");
        return {
            phase: findChild(text.roll, "peek").phase,
            now: { y: now.y, opacity: now.opacity },
            old: { y: old.y, opacity: old.opacity },
            stands: [standing.y, findChild(standing, "now").y, findChild(standing, "now").opacity, text.implicitWidth].join()
        };
    }

    function test_the_old_digit_leaves_upwards_and_the_new_one_rises_from_below_over_duration_moderate() {
        const width = text.implicitWidth;
        const frames = Frames.record(text.Window.window, snapshot);
        text.text = "14:38";
        compare(findChild(text.roll, "run").duration, 400);
        tryVerify(() => !text.roll.running);
        frames.stop();
        const seen = frames.frames.filter(frame => frame !== null);
        verify(seen.some(frame => frame.phase > 0 && frame.phase < 1), "a frame on the way was drawn");
        const travel = 0.4 * text.height;
        for (const frame of seen) {
            fuzzyCompare(frame.old.y, -travel * (1 - frame.old.opacity), 0.01, "out upwards as it fades");
            fuzzyCompare(frame.now.y, travel * (1 - frame.now.opacity), 0.01, "in from below as it fades in");
            if (frame.phase >= 0.6)
                fuzzyCompare(frame.old.opacity, 0, 0.001, "gone after 0.6 of the time");
            if (frame.phase <= 0.2)
                fuzzyCompare(frame.now.opacity, 0, 0.001, "waits for 0.2 of the time");
            compare(frame.stands, `0,0,1,${width}`, "the others stand and the text keeps its width");
        }
    }

    // The curve's height at `time`, worked out by hand: y at the point whose x is `time`.
    function curveAt(curve: var, time: real): real {
        const at = (a, b, t) => 3 * a * t * (1 - t) ** 2 + 3 * b * t * t * (1 - t) + t ** 3;
        let low = 0, high = 1;
        for (let i = 0; i < 40; i++) {
            const mid = (low + high) / 2;
            [low, high] = at(curve[0], curve[2], mid) < time ? [mid, high] : [low, mid];
        }
        return at(curve[1], curve[3], low);
    }

    function test_the_old_digit_goes_on_ease_out_and_the_new_one_comes_on_ease_in_data() {
        return [0.3, 0.45, 0.6, 0.8].map(phase => ({ tag: `at ${phase}`, phase }));
    }

    function test_the_old_digit_goes_on_ease_out_and_the_new_one_comes_on_ease_in(data) {
        text.text = "14:38";
        findChild(text.roll, "run").pause();
        findChild(text.roll, "peek").phase = data.phase;
        const frame = snapshot();
        fuzzyCompare(1 - frame.old.opacity, curveAt(Tokens.easeOut, Math.min(1, data.phase / 0.6)), 0.002);
        fuzzyCompare(frame.now.opacity, curveAt(Tokens.easeIn, (data.phase - 0.2) / 0.8), 0.002);
    }

    function test_a_second_change_during_the_roll_rolls_from_its_start_to_the_newest_text() {
        text.text = "14:40";
        const peek = findChild(text.roll, "peek");
        tryVerify(() => peek.phase > 0.2);
        text.text = "14:41";
        verify(peek.phase < 0.05, `${peek.phase}`);
        compare(words(text.roll, "standing", "now"), ["14:4"]);
        compare(words(text.roll, "rolling", "now"), ["1"]);
        compare(words(text.roll, "rolling", "old"), ["0"]);
        tryVerify(() => !text.roll.running);
        compare(text.text, "14:41");
    }

    function test_a_text_that_was_empty_stands_at_once() {
        const late = createTemporaryObject(textComponent, testCase, { text: "" });
        late.text = "14:39";
        verify(!late.roll.running);
        late.text = "14:40";
        verify(late.roll.running);
    }

    function test_the_last_frame_of_the_roll_looks_like_the_text_at_rest() {
        text.text = "11:47";
        const run = findChild(text.roll, "run");
        run.pause();
        findChild(text.roll, "peek").phase = 1;
        waitForRendering(text);
        const rolled = grabImage(text);
        run.complete();
        waitForRendering(text);
        verify(!text.roll.running);
        verify(rolled.equals(grabImage(text)), "nothing shifts as the text takes over");
    }

    function test_at_rest_the_text_shows_itself_and_nothing_runs() {
        text.text = "14:40";
        tryVerify(() => !text.roll.running);
        compare(text.color, "#000000");
        compare(pieces(text.roll, "standing").length + pieces(text.roll, "rolling").length, 0);
    }

    function test_the_text_is_the_new_one_at_once_for_whoever_reads_it() {
        text.text = "14:40";
        verify(text.roll.running);
        compare(text.text, "14:40");
        verify(pieces(text.roll, "rolling").every(item => findChild(item, "now").Accessible.ignored && findChild(item, "old").Accessible.ignored));
    }

    function test_reduced_motion_changes_the_digits_at_once() {
        Prefs.motion = "off";
        text.text = "14:40";
        verify(!text.roll.running);
        compare(text.color, "#000000");
    }

    function test_a_hidden_text_changes_at_once() {
        text.visible = false;
        text.text = "14:40";
        verify(!text.roll.running);
        text.visible = true;
        text.text = "14:41";
        verify(text.roll.running, "shown again it rolls");
    }

    function test_a_text_in_a_window_that_is_not_shown_changes_at_once() {
        const window = createTemporaryObject(windowComponent, testCase);
        const inside = findChild(window, "inside");
        inside.text = "14:40";
        verify(!inside.roll.running);
        window.visible = true;
        inside.text = "14:41";
        verify(inside.roll.running, "shown it rolls");
    }

    function test_the_app_bars_clock_rolls_its_minute_keeps_its_width_and_leaves_the_date_standing() {
        const clock = createTemporaryObject(clockComponent, testCase);
        waitForRendering(clock);
        const width = clock.implicitWidth;
        clock.now = new Date(2026, 9, 20, 14, 40);
        const [time, date] = ["time", "date"].map(name => findChild(clock, name));
        verify(time.color.a === 0 && date.color.a === 1, "the time rolls, the date stands");
        compare(clock.implicitWidth, width);
        clock.now = new Date(2026, 9, 21, 0, 0);
        verify(date.color.a === 0, "at midnight the date rolls too");
    }

    function test_the_app_bars_clock_behind_a_level_display_changes_at_once() {
        const clock = createTemporaryObject(clockComponent, testCase);
        waitForRendering(clock);
        clock.opacity = 0;
        clock.now = new Date(2026, 9, 21, 0, 0);
        clock.opacity = 1;
        verify(["time", "date"].every(name => findChild(clock, name).color.a === 1));
    }
}
