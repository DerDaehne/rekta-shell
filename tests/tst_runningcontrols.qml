pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import State
import "../shell"
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "RunningControls"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1400
    height: 400

    readonly property var offline: ({ key: "offline", word: "offline", status: "warning", name: "offline", reason: "" })
    // Words wider than "more", so that the leading side is the one a full bar lacks room on.
    readonly property var offlineWithWords: ({ key: "offline", word: "offline, no network anywhere", status: "warning", name: "offline", reason: "" })

    // A window as the shell's window model has it.
    component FakeWindow: QtObject {
        property string uuid
        property string app
        property string title
        property string icon
        property bool active: false
        property bool minimized: false
        property int activations: 0
        property int minimisings: 0

        function activate() {
            activations++;
        }

        function toggleMinimized() {
            minimisings++;
        }
    }

    FakeWindow { id: konsole; uuid: "k"; app: "Konsole"; title: "~ : bash"; active: true }
    FakeWindow { id: dolphin; uuid: "d"; app: "Dolphin"; title: "Downloads" }
    FakeWindow { id: kate; uuid: "t"; app: "Kate"; title: "week plan.md" }
    FakeWindow { id: nameless; uuid: "n" }
    FakeWindow { id: firefox; uuid: "f"; app: "Firefox"; title: "Rekta Design" }

    Component {
        id: sceneComponent

        Rectangle {
            id: scene

            property alias bar: sceneBar
            property alias middle: line
            property alias clock: slot
            property var windows: [konsole, dolphin, kate]
            property var front: konsole
            property real barWidth: 1400
            property var words: [testCase.offline]
            property real reserve: 0
            property bool withBack: false

            width: 1400
            height: 120
            color: Tokens.color.bg

            AppBar {
                id: sceneBar

                y: scene.height - height
                width: scene.barWidth
                area: Qt.size(scene.barWidth, 400)
                centre: slot
                centreReserve: scene.reserve

                AppBarButton { objectName: "back"; icon: "window"; text: "zu"; priority: 3; present: scene.withBack }
                AppBarStatus { objectName: "words"; keys: ["offline"]; words: scene.words; more: model.more }
                AppBarMiddle { id: line; objectName: "middle"; parts: ["~ : bash"] }
                RunningControls {
                    appBar: sceneBar
                    windows: scene.windows
                    front: scene.front
                }
                AppBarClock { id: slot; locale: Qt.locale("de_DE"); now: new Date(2026, 11, 7, 12, 45) }
                AppBarButton { objectName: "background"; icon: "window"; text: "im hintergrund"; priority: 0 }
                AppBarButton { objectName: "bell"; icon: "bell"; text: "meldungen"; priority: 2 }
                AppBarButton { objectName: "tune"; icon: "tune"; text: "steuerung"; priority: 1 }

                StatusWords { id: model }
            }
        }
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    // Hands the bar a list of windows again the moment its target has faded out.
    Component {
        id: comebackComponent

        Connections {
            property var windows

            function onFadingChanged() {
                if (!(target as AppBarButton).fading)
                    testCase.scene.windows = windows;
            }
        }
    }

    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })
    property var scene
    property AppBar bar

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "on";
        for (const window of [konsole, dolphin, kate, firefox]) {
            window.activations = 0;
            window.minimisings = 0;
            window.active = window === konsole;
        }
    }

    function cleanup() {
        Prefs.theme = "system";
        Prefs.motion = "system";
        Tips.hide();
    }

    function makeScene(properties) {
        scene = createTemporaryObject(sceneComponent, testCase, properties ?? {});
        bar = scene.bar;
        settle();
        return scene;
    }

    function settle() {
        tryVerify(() => bar.ready && !bar.settling && !bar.gliding && runs().every(control => !control.held && control.opacity === 1 || !control.visible), 3000);
    }

    // The running controls the bar holds, fading ones too, in their order among its children.
    function runs(): var {
        return bar.buttons().filter(control => control.running);
    }

    // Those standing in the bar, from its leading edge.
    function standing(): var {
        return runs().filter(control => control.visible && !control.overflowed).sort((a, b) => a.x - b.x);
    }

    function names(controls: var): string {
        return controls.map(control => control.text).join(",");
    }

    function endOf(item: Item): real {
        return item.x + item.width;
    }

    // The middle of the unit of the windows standing and the clock; the clock's alone without a window.
    function unitCentre(): real {
        const group = standing();
        return ((group.length > 0 ? group[0].x : scene.clock.x) + endOf(scene.clock)) / 2;
    }

    // The width of a bar whose sides have just the room they need, the leading one for the state words and the trailing
    // one for "more", while the first `count` windows stand in the unit.
    function widthHolding(count: int): real {
        const group = standing().slice(0, count);
        const side = Math.max(findChild(bar, "words").width, bar.more.implicitWidth);
        const unit = scene.clock.implicitWidth + (count > 0 ? bar.gap + group.reduce((sum, control) => sum + control.width, 0) + bar.gap * (count - 1) : 0);
        return 2 * (bar.padding + side + bar.gap) + unit;
    }

    function test_the_three_windows_used_last_stand_in_that_order_as_one_group_against_the_clock() {
        makeScene();
        compare(names(standing()), "Konsole,Dolphin,Kate");
        const group = standing();
        group.slice(1).forEach((control, i) => compare(control.x, group[i].x + group[i].width + bar.gap, `${control.text} stands space-xs after the one before`));
        const last = group[group.length - 1];
        compare(last.x + last.width + bar.gap, scene.clock.x, "the last one stands space-xs before the clock");
        verify(Math.abs(unitCentre() - bar.width / 2) <= 1, `the group and the clock stand in the centre together: ${unitCentre()}`);
    }

    function test_the_state_words_keep_the_leading_edge_and_the_middle_line_stands_between_them_and_the_group() {
        makeScene();
        const words = findChild(bar, "words");
        compare(words.x, bar.padding, "the state words at the bar's leading edge");
        verify(scene.middle.visible, "the middle line shows");
        verify(scene.middle.x >= words.x + words.width, "the middle line after the state words");
        verify(scene.middle.x + scene.middle.width <= standing()[0].x, "the middle line ends before the group");
    }

    function test_each_shows_its_program_and_is_read_and_listed_as_program_and_window() {
        makeScene();
        const control = standing()[2];
        compare(findChild(control, "label").text, "Kate");
        compare(control.words, "Kate, week plan.md");
        compare(control.Accessible.name, "Kate, week plan.md");
        compare(control.tip, "week plan.md");
    }

    function test_the_window_title_shows_as_tooltip_when_focus_reaches_the_control() {
        makeScene();
        const control = standing()[1];
        control.forceActiveFocus(Qt.TabFocusReason);
        compare(Tips.text, "Downloads");
        compare(Tips.target, findChild(control, "box"));
    }

    function test_the_one_in_front_is_in_the_primary_colour_and_selected_the_others_stand_back() {
        makeScene({ front: dolphin });
        const [first, second, third] = standing();
        compare(second.ink, Tokens.color.textPrimary);
        verify(second.Accessible.selected, "the one in front is the selected one");
        for (const other of [first, third]) {
            compare(other.ink, Tokens.color.textContrastHigh, `${other.text} stands back`);
            verify(!other.Accessible.selected, `${other.text} is not selected`);
        }
    }

    function test_a_long_program_name_is_cut_at_two_tile_units() {
        konsole.app = "A program with a very long name that would never fit into one control of the bar";
        try {
            makeScene();
            const control = standing()[0];
            compare(control.width, 2 * Tokens.tileUnit);
            verify(findChild(control, "label").truncated, "its name ends in an ellipsis");
        } finally {
            konsole.app = "Konsole";
        }
    }

    function test_a_switch_glides_the_chosen_one_to_the_front_with_its_control_and_focus() {
        makeScene();
        const chosen = standing()[2];
        chosen.forceActiveFocus(Qt.TabFocusReason);
        const from = chosen.x;
        scene.windows = [kate, konsole, dolphin];
        tryVerify(() => bar.gliding, 1000, "the controls glide");
        bar.reflow.run.pause();
        bar.reflow.progress = 0.5;
        verify(chosen.x < from && chosen.x > standing()[0].x - 1, "halfway the chosen one is on its way to the front");
        bar.reflow.run.resume();
        settle();
        compare(names(standing()), "Kate,Konsole,Dolphin");
        compare(standing()[0], chosen, "the same control stands in front");
        verify(chosen.activeFocus, "the focus stays on it");
    }

    function test_a_window_that_drops_out_fades_out_and_one_that_comes_in_fades_in_after_the_others_made_room() {
        makeScene();
        const leaving = standing()[2];
        scene.windows = [firefox, konsole, dolphin];
        tryVerify(() => leaving.fading, 1000, "Kate fades out first");
        verify(!bar.gliding, "nothing glides while it fades");
        tryVerify(() => bar.gliding, 2000, "then the others make room");
        const coming = runs().find(control => control.text === "Firefox");
        verify(!coming.visible, "Firefox waits unseen while they glide");
        settle();
        compare(names(standing()), "Firefox,Konsole,Dolphin");
        tryVerify(() => runs().length === 3, 3000, "Kate's control is let go");
    }

    function test_a_closed_window_lets_its_control_go_once_it_has_faded() {
        makeScene();
        scene.windows = [konsole, dolphin];
        tryVerify(() => runs().length === 2, 3000, "Kate's control is gone");
        settle();
        compare(names(standing()), "Konsole,Dolphin");
    }

    function test_when_the_bar_is_full_the_middle_gives_way_first_then_the_one_used_longest_ago_and_the_one_in_front_last() {
        makeScene({ words: [offlineWithWords] });
        const holding = [0, 1, 2, 3].map(widthHolding);
        // The leading side holds just the words beside the unit of three windows and the clock, with nothing to spare.
        scene.barWidth = Math.ceil(holding[3]);
        settle();
        verify(!scene.middle.visible || scene.middle.width < 1, `the middle has given all its room: ${scene.middle.width}`);
        compare(names(standing()), "Konsole,Dolphin,Kate", "every running thing still stands");
        scene.barWidth = Math.ceil(holding[2]);
        settle();
        compare(names(standing()), "Konsole,Dolphin", "Kate, used longest ago, went first");
        scene.barWidth = Math.ceil(holding[1]);
        settle();
        compare(names(standing()), "Konsole", "the one in front goes last");
        const order = bar.candidates().map(control => control.text);
        compare(order.slice(0, 3).join(","), "Kate,Dolphin,Konsole", "the bar gives them away before any command");
        scene.barWidth = 400;
        settle();
        compare(names(standing()), "", "with no room all of them are in more");
    }

    function test_the_one_in_front_gives_way_last_also_when_it_is_not_the_one_used_last() {
        makeScene({ front: dolphin });
        compare(bar.candidates().slice(0, 3).map(control => control.text).join(","), "Kate,Konsole,Dolphin");
    }

    function test_more_lists_the_running_things_by_program_and_window() {
        makeScene();
        scene.barWidth = Math.ceil(widthHolding(1));
        settle();
        verify(bar.plan.more, "more shows");
        const listed = bar.plan.moved.filter(control => control.running).map(control => control.words);
        compare(listed.join(" | "), "Dolphin, Downloads | Kate, week plan.md", "the one in front still stands");
    }

    function test_a_press_brings_a_window_to_the_front_and_on_the_active_one_in_front_minimises_it() {
        makeScene();
        const [front, second] = standing();
        mouseClick(second, second.width / 2, second.height / 2);
        compare(dolphin.activations, 1, "a press brings Dolphin to the front");
        compare(dolphin.minimisings, 0);
        mouseClick(front, front.width / 2, front.height / 2);
        compare(konsole.minimisings, 1, "a press on the active one in front minimises it");
        compare(konsole.activations, 0);
        konsole.active = false;
        mouseClick(front, front.width / 2, front.height / 2);
        compare(konsole.activations, 1, "without the keyboard it comes to the front instead");
    }

    function test_enter_and_space_press_the_focused_control() {
        makeScene();
        const third = standing()[2];
        third.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Space);
        compare(kate.activations, 2);
    }

    function test_a_title_change_changes_the_words_and_lays_nothing_out_again() {
        makeScene();
        const spy = createTemporaryObject(spyComponent, testCase, { target: bar, signalName: "planChanged" });
        kate.title = "week plan.md *";
        compare(standing()[2].words, "Kate, week plan.md *");
        compare(spy.count, 0, "the bar keeps its plan");
        kate.title = "week plan.md";
    }

    // The bar as one painted frame has it. A window's afterAnimating comes once per frame, after the animations have
    // moved and before the scene is drawn, so what a handler reads is what the frame shows.
    function recordFrames(): var {
        const window = testCase.Window.window;
        const shots = [];
        const take = () => shots.push(shot());
        window.afterAnimating.connect(take);
        return { shots, stop: () => window.afterAnimating.disconnect(take) };
    }

    function shot(): var {
        const words = bar.statusItem.controls();
        const parts = [scene.middle, scene.clock].concat(runs(), words, bar.buttons().filter(control => !control.running && !words.includes(control)));
        const at = { clock: scene.clock.x };
        runs().forEach(control => (at[control.text] = control.x));
        return {
            at,
            progress: bar.reflow.progress,
            gliding: bar.gliding,
            windowsShown: runs().filter(control => control.visible).length,
            parts: parts.filter(part => part.visible && part.width > 0).map(part => ({ name: part.objectName || part.text, left: part.x, right: part.x + part.width })).sort((a, b) => a.left - b.left)
        };
    }

    function verifyClear(shots: var, what: string) {
        verify(shots.length > 0, `${what}: frames were drawn`);
        shots.forEach((frame, i) => {
            for (let k = 1; k < frame.parts.length; k++)
                verify(frame.parts[k - 1].right <= frame.parts[k].left + 0.5, `${what}, frame ${i}: ${frame.parts[k - 1].name} runs into ${frame.parts[k].name}`);
        });
    }

    // Waits until the bar holds `count` windows and has laid itself out.
    function bring(list: var, count: int) {
        scene.windows = list;
        scene.front = list.length > 0 ? list[0] : null;
        tryVerify(() => runs().filter(control => control.present).length === count, 3000);
        settle();
    }

    // When the glide of the bar began, from the change of `gliding`: the animation starts inside the same call.
    function stampGlide(): var {
        const stamp = { since: 0 };
        bar.glidingChanged.connect(() => {
            if (bar.gliding && stamp.since === 0)
                stamp.since = Date.now();
        });
        return stamp;
    }

    function test_the_windows_and_the_clock_stand_as_one_unit_in_the_middle_with_none_one_two_and_three_windows_at_two_widths() {
        for (const barWidth of [1400, 1100]) {
            for (const count of [0, 1, 2, 3]) {
                makeScene({ barWidth, windows: [konsole, dolphin, kate].slice(0, count), front: count > 0 ? konsole : null });
                const where = `${count} windows at ${barWidth}px`;
                compare(standing().length, count, where);
                verify(Math.abs(unitCentre() - barWidth / 2) <= 1, `${where}: the unit stands in the middle, at ${unitCentre()}`);
                if (count === 0)
                    compare(scene.clock.x, Math.round((barWidth - scene.clock.width) / 2), `${where}: the clock alone stands in the middle`);
                const row = standing().concat([scene.clock]);
                row.slice(1).forEach((part, i) => compare(part.x, endOf(row[i]) + bar.gap, `${where}: ${part.objectName || part.text} stands space-xs after the one before`));
                scene.destroy();
            }
        }
    }

    function test_the_first_window_moves_the_clock_half_the_group_s_width_and_its_gap_towards_the_trailing_side_over_duration_moderate_along_ease_base() {
        makeScene({ windows: [], front: null });
        const from = scene.clock.x;
        const steps = Glide.record(bar.reflow, "progress");
        const glide = stampGlide();
        scene.windows = [konsole];
        scene.front = konsole;
        tryVerify(() => bar.gliding, 3000, "the clock glides");
        bar.reflow.run.pause();
        const along = [0.25, 0.5, 0.75].map(share => {
            bar.reflow.progress = easeBase.valueForProgress(share);
            return { share, at: scene.clock.x };
        });
        bar.reflow.run.resume();
        tryVerify(() => standing().length === 1, 3000);
        settle();
        const to = scene.clock.x;
        const width = standing()[0].width;
        verify(Math.abs(to - (from + (width + bar.gap) / 2)) <= 1, `the clock moved half of ${width} and the gap: ${from} to ${to}`);
        along.forEach(point => verify(Math.abs(point.at - (from + (to - from) * easeBase.valueForProgress(point.share))) <= 1, `at ${point.share} of the time it stands at ${point.at}`));
        verify(glide.since > 0, "the bar glided");
        verify(steps.length > 0 && steps[steps.length - 1].value === 1, "the glide ran to its end");
    }

    function test_the_last_window_leaving_moves_the_clock_back_to_the_middle_over_duration_moderate_along_ease_base() {
        makeScene({ windows: [konsole], front: konsole });
        const from = scene.clock.x;
        scene.windows = [];
        scene.front = null;
        tryVerify(() => bar.gliding, 3000, "the clock glides");
        const middle = Math.round((bar.width - scene.clock.width) / 2);
        bar.reflow.run.pause();
        const along = [0.25, 0.5, 0.75].map(share => {
            bar.reflow.progress = easeBase.valueForProgress(share);
            return { share, at: scene.clock.x };
        });
        bar.reflow.run.resume();
        tryVerify(() => runs().length === 0, 3000);
        settle();
        compare(scene.clock.x, middle, "the clock alone stands in the middle again");
        along.forEach(point => verify(Math.abs(point.at - (from + (middle - from) * easeBase.valueForProgress(point.share))) <= 1, `at ${point.share} of the time it stands at ${point.at}`));
    }

    function test_the_glide_of_the_unit_takes_duration_moderate_and_runs_along_ease_base() {
        makeScene({ windows: [], front: null });
        const ticks = Glide.ticks(testCase);
        const steps = Glide.record(bar.reflow, "progress");
        const glide = stampGlide();
        bring([konsole], 1);
        verify(glide.since > 0, "the bar glided");
        const stray = Glide.strayOf([{ steps, from: 0, to: 1 }], Tokens.durationModerate, easeBase, glide.since, ticks);
        verify(stray < 0.06, `the glide runs over duration-moderate along ease-base, off by ${stray}`);
    }

    function test_no_frame_shows_the_clock_at_its_new_place_before_its_glide_has_started_and_none_shows_a_window_over_it() {
        makeScene({ windows: [], front: null });
        const from = scene.clock.x;
        const frames = recordFrames();
        bring([konsole], 1);
        frames.stop();
        const to = scene.clock.x;
        const moving = frames.shots.filter(frame => frame.gliding);
        verify(moving.length >= 2, `the glide drew ${moving.length} frames`);
        verify(moving[0].progress < 0.3, `the first frame of the glide stands near its start, at ${moving[0].progress}`);
        frames.shots.forEach((frame, i) => {
            verify(frame.at.clock >= from && frame.at.clock <= to, `frame ${i}: the clock is on its way, at ${frame.at.clock}`);
            if (!frame.gliding && frame.windowsShown === 0)
                compare(frame.at.clock, from, `frame ${i}: the clock stands until the glide starts`);
            if (frame.gliding)
                compare(frame.windowsShown, 0, `frame ${i}: the window waits unseen while the clock glides`);
            if (frame.gliding && frame.progress < 0.5)
                verify(frame.at.clock < to, `frame ${i}: the clock is not yet at its end`);
        });
        for (let i = 1; i < frames.shots.length; i++)
            verify(frames.shots[i].at.clock >= frames.shots[i - 1].at.clock, `frame ${i}: the clock never goes back`);
        verifyClear(frames.shots, "a window coming");
    }

    function test_a_change_in_the_middle_of_a_glide_starts_where_the_clock_is_seen_and_not_where_it_was_going() {
        makeScene({ windows: [], front: null });
        const from = scene.clock.x;
        scene.windows = [konsole];
        scene.front = konsole;
        tryVerify(() => bar.gliding, 3000, "the clock glides");
        bar.reflow.run.pause();
        bar.reflow.progress = 0.5;
        const seen = scene.clock.x;
        const first = scene.clock.x + (kate.title.length * 0);
        const steps = Glide.record(scene.clock, "x");
        scene.windows = [dolphin, konsole];
        scene.front = dolphin;
        tryVerify(() => runs().filter(control => control.present).length === 2, 3000);
        tryVerify(() => bar.gliding && bar.reflow.run.running, 1000, "a new glide starts");
        settle();
        const to = scene.clock.x;
        verify(to > seen + 5, `it goes on to the new end: ${seen} to ${to}`);
        verify(steps.length > 0 && Math.abs(steps[0].value - seen) <= 0.2 * (to - seen) + 1, `the new glide starts where the clock was seen (${seen}), at ${steps[0].value}`);
        verify(steps.every(step => step.value >= seen - 1), "the clock never goes back towards where it began");
        verify(first >= from, "the first glide had moved it");
    }

    function test_a_window_coming_in_front_moves_the_others_and_the_clock_alike_so_that_their_gaps_stay() {
        makeScene({ windows: [konsole, dolphin], front: konsole });
        const gaps = () => ({ konsole: scene.clock.x - standing().find(control => control.text === "Konsole").x, dolphin: scene.clock.x - standing().find(control => control.text === "Dolphin").x });
        const before = gaps();
        const start = { konsole: runs().find(control => control.text === "Konsole").x, clock: scene.clock.x };
        const frames = recordFrames();
        bring([firefox, konsole, dolphin], 3);
        frames.stop();
        const moving = frames.shots.filter(frame => frame.gliding && frame.progress > 0 && frame.progress < 1);
        verify(moving.length >= 2, `the glide drew ${moving.length} frames`);
        verify(scene.clock.x > start.clock + 10, "the clock moved towards the trailing side");
        verify(runs().find(control => control.text === "Konsole").x > start.konsole + 10, "so did the windows that stood");
        moving.forEach((frame, i) => {
            verify(Math.abs(frame.at.clock - frame.at.Konsole - before.konsole) <= 1, `frame ${i}: Konsole keeps its gap to the clock`);
            verify(Math.abs(frame.at.clock - frame.at.Dolphin - before.dolphin) <= 1, `frame ${i}: Dolphin keeps its gap to the clock`);
        });
        verifyClear(frames.shots, "a window coming in front");
    }

    function test_under_reduced_motion_the_unit_stands_at_once_and_so_does_a_bar_whose_width_changed() {
        Prefs.motion = "off";
        compare(Tokens.durationModerate, 0);
        makeScene({ windows: [], front: null });
        const from = scene.clock.x;
        const frames = recordFrames();
        bring([konsole], 1);
        frames.stop();
        const to = scene.clock.x;
        verify(to > from, "the clock moved");
        verify(frames.shots.every(frame => !frame.gliding && (frame.at.clock === from || frame.at.clock === to)), "no frame shows it on its way");
        scene.barWidth = 1100;
        verify(!bar.gliding, "the bar did not glide");
        verify(Math.abs(unitCentre() - 550) <= 1, `the unit stands in the new middle at once: ${unitCentre()}`);
    }

    function test_a_bar_whose_width_changed_lays_the_unit_out_at_once_also_with_motion_on() {
        makeScene();
        const clockAt = scene.clock.x;
        scene.barWidth = 1100;
        verify(!bar.gliding, "the bar did not glide");
        verify(Math.abs(unitCentre() - 550) <= 1, `the unit stands in the new middle at once: ${unitCentre()}`);
        verify(scene.clock.x !== clockAt, "the clock has moved");
        compare(names(standing()), "Konsole,Dolphin,Kate");
    }

    function test_each_side_has_half_the_bar_less_half_the_unit_to_the_pixel() {
        makeScene({ words: [offlineWithWords] });
        const holding = [0, 1, 2, 3].map(widthHolding);
        scene.barWidth = holding[3];
        settle();
        compare(names(standing()), "Konsole,Dolphin,Kate", "at exactly its room the leading side holds the state words");
        compare(scene.middle.width, 0, "and has nothing left for the middle line");
        scene.barWidth = holding[3] - 2;
        settle();
        compare(names(standing()), "Konsole,Dolphin", "a pixel less on each side and Kate goes");
        verify(Math.abs(unitCentre() - bar.width / 2) <= 1, "the unit stays in the middle");
    }

    function test_the_windows_also_give_way_when_the_unit_leaves_the_trailing_side_less_room_than_more_needs() {
        makeScene({ words: [] });
        const holding = [0, 1, 2, 3].map(widthHolding);
        scene.barWidth = holding[3];
        settle();
        compare(names(standing()), "Konsole,Dolphin,Kate", "at exactly the room more needs they all stand");
        scene.barWidth = holding[3] - 2;
        settle();
        compare(names(standing()), "Konsole,Dolphin", "a pixel less on each side and Kate goes though the leading side has room");
        verify(bar.more.visible, "more shows");
        verify(Math.abs(unitCentre() - bar.width / 2) <= 1, "the unit stays in the middle");
        verify(endOf(bar.more) <= bar.width - bar.padding + 0.5, "more stands within the bar");
    }

    function test_a_command_on_the_leading_side_stays_while_the_windows_give_way_to_a_crowded_trailing_side() {
        makeScene({ words: [], withBack: true });
        const back = findChild(bar, "back");
        const holding = [0, 1, 2, 3].map(widthHolding);
        scene.barWidth = holding[0] - 2;
        settle();
        compare(names(standing()), "", "the unit leaves the trailing side less than more even with the clock alone: all windows are in more");
        verify(back.width < bar.more.implicitWidth, "premise: the command needs less than more");
        verify(back.visible && !back.overflowed, "the command on the leading side stays");
    }

    function test_the_middle_line_ends_before_the_unit_and_the_state_words_never_move_into_more() {
        makeScene({ windows: [], front: null });
        const alone = endOf(scene.middle);
        compare(alone, scene.clock.x - bar.gap, "without a window it ends a gap before the clock");
        bring([konsole, dolphin, kate], 3);
        compare(endOf(scene.middle), standing()[0].x - bar.gap, "with windows it ends a gap before the first of them");
        verify(endOf(scene.middle) < alone, "it has less room than before");
        const words = findChild(bar, "words");
        for (const width of [900, 500, 300]) {
            scene.barWidth = width;
            settle();
            verify(!bar.plan.moved.includes(words), `${width}px: the state words stay`);
            verify(words.visible && words.x === bar.padding, `${width}px: they keep the leading edge`);
        }
        verify(bar.plan.moved.length > 0 && !scene.middle.visible, "the middle line has gone once something has given way");
    }

    function test_a_display_wider_than_the_clock_keeps_the_unit_in_the_middle_and_the_clock_where_it_stands() {
        makeScene();
        const clockAt = scene.clock.x;
        scene.reserve = 200;
        settle();
        const right = scene.clock.x + (scene.clock.width + 200) / 2;
        verify(Math.abs((standing()[0].x + right) / 2 - bar.width / 2) <= 1, "the group and the display room stand in the middle");
        verify(Math.abs(scene.clock.x - clockAt) <= 1, `the clock stands where it did: ${clockAt}, ${scene.clock.x}`);
        scene.reserve = 0;
        settle();
        verify(Math.abs(unitCentre() - bar.width / 2) <= 1);
    }

    function test_a_window_giving_way_to_a_wider_display_fades_out_first_and_the_unit_then_glides_and_stays_in_the_middle() {
        makeScene({ words: [offlineWithWords] });
        scene.barWidth = widthHolding(3);
        settle();
        compare(names(standing()), "Konsole,Dolphin,Kate");
        const frames = recordFrames();
        scene.reserve = 120;
        tryVerify(() => runs().some(control => control.fading), 3000, "Kate fades out");
        verify(!bar.gliding, "nothing glides while she fades");
        tryVerify(() => bar.gliding, 3000, "then the unit glides");
        settle();
        frames.stop();
        compare(names(standing()), "Konsole,Dolphin", "Kate has gone into more");
        verify(Math.abs((standing()[0].x + scene.clock.x + (scene.clock.width + 120) / 2) / 2 - bar.width / 2) <= 1, "the group and the display room stand in the middle");
        verifyClear(frames.shots, "a window giving way");
    }

    function test_each_bar_has_its_own_unit_and_one_without_windows_has_the_clock_in_the_middle() {
        const withWindows = makeScene();
        const withBar = bar;
        const without = createTemporaryObject(sceneComponent, testCase, { windows: [], front: null, y: 200 });
        const withoutBar = without.bar;
        tryVerify(() => withoutBar.ready);
        compare(without.clock.x, Math.round((withoutBar.width - without.clock.width) / 2));
        verify(withWindows.clock.x > without.clock.x, "the bar with windows has its clock further towards the trailing side");
        compare(withBar.width, withoutBar.width);
    }

    function test_tab_and_reading_order_stay_logical_the_windows_before_the_clock() {
        makeScene();
        const [first, second, third] = standing();
        first.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        verify(second.activeFocus, "Tab goes to the next window");
        keyClick(Qt.Key_Tab);
        verify(third.activeFocus, "and the next");
        keyClick(Qt.Key_Tab);
        verify(scene.clock.activeFocus, "then the clock");
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(third.activeFocus, "Shift+Tab goes back");
        compare(third.Accessible.name, "Kate, week plan.md");
    }

    function test_a_window_whose_program_has_no_name_stands_in_the_unit_in_front_of_the_others_at_once() {
        makeScene({ windows: [konsole, dolphin], front: konsole });
        bring([nameless, konsole, dolphin], 3);
        compare(standing()[0].text, "", "it stands in front");
        compare(names(standing()), ",Konsole,Dolphin");
        verify(Math.abs(unitCentre() - bar.width / 2) <= 1, `the unit stands in the middle: ${unitCentre()}`);
        const row = standing().concat([scene.clock]);
        row.slice(1).forEach((part, i) => compare(part.x, endOf(row[i]) + bar.gap));
    }

    function test_the_calendar_opens_centred_under_the_clock_also_while_the_clock_glides() {
        makeScene({ windows: [], front: null });
        const place = () => bar.floatPlace(scene.clock, Qt.size(300, 200), "centre");
        const watcher = createTemporaryQmlObject(`import QtQuick
            QtObject { property var place }`, testCase);
        watcher.place = Qt.binding(() => place());
        verify(Math.abs(watcher.place.x + 150 - scene.clock.x - scene.clock.width / 2) <= 1, "centred under the clock in the middle");
        scene.windows = [konsole];
        scene.front = konsole;
        tryVerify(() => bar.gliding, 3000);
        bar.reflow.run.pause();
        bar.reflow.progress = 0.5;
        verify(Math.abs(watcher.place.x + 150 - scene.clock.x - scene.clock.width / 2) <= 1, "and half way");
        bar.reflow.run.complete();
        settle();
        verify(Math.abs(watcher.place.x + 150 - scene.clock.x - scene.clock.width / 2) <= 1, "and where the clock has gone");
        verify(Math.abs(watcher.place.x + 150 - bar.width / 2) > 5, "which is not the middle of the bar");
        watcher.destroy();
    }

    function test_a_window_going_while_the_clock_glides_and_one_coming_never_lie_over_each_other_or_the_clock() {
        makeScene({ windows: [konsole, dolphin], front: konsole });
        const frames = recordFrames();
        scene.windows = [konsole];
        tryVerify(() => bar.settling, 1000, "Dolphin fades out");
        scene.windows = [firefox, konsole];
        scene.front = firefox;
        tryVerify(() => runs().filter(control => control.present).length === 2, 3000);
        tryVerify(() => bar.gliding, 3000);
        scene.windows = [kate, firefox, konsole];
        scene.front = kate;
        tryVerify(() => runs().filter(control => control.present).length === 3, 3000);
        settle();
        scene.windows = [];
        scene.front = null;
        tryVerify(() => runs().length === 0, 3000);
        settle();
        frames.stop();
        verifyClear(frames.shots, "windows coming and going");
        compare(scene.clock.x, Math.round((bar.width - scene.clock.width) / 2));
    }

    function test_quick_opening_and_closing_never_lays_a_window_over_the_gliding_clock() {
        makeScene({ windows: [], front: null });
        const frames = recordFrames();
        for (let round = 0; round < 3; round++) {
            scene.windows = [konsole];
            scene.front = konsole;
            tryVerify(() => bar.gliding || standing().length === 1, 3000);
            scene.windows = [];
            scene.front = null;
            tryVerify(() => runs().filter(control => control.present).length === 0, 3000);
        }
        scene.windows = [konsole, dolphin];
        scene.front = konsole;
        tryVerify(() => runs().filter(control => control.present).length === 2, 3000);
        settle();
        frames.stop();
        verifyClear(frames.shots, "quick opening and closing");
        verify(Math.abs(unitCentre() - bar.width / 2) <= 1, "the unit ends in the middle");
    }

    // The bar at 1400 px with none, one and three windows, the one in front first, and at 760 px with three, in light and dark.
    function test_contact_sheet() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const sheet = createTemporaryObject(sheetComponent, testCase);
            waitForRendering(sheet);
            wait(Tokens.durationModerate + Tokens.durationShort + 100);
            grabImage(sheet).save(`runningcontrols-sheet-${theme}.png`);
        }
    }

    Component {
        id: sheetComponent

        Rectangle {
            width: 1400
            height: 336
            color: Tokens.color.bg

            component SheetBar: AppBar {
                id: sheetBar

                property var windows: [konsole, dolphin, kate]

                area: Qt.size(width, 160)
                centre: sheetClock

                AppBarStatus { keys: ["offline"]; words: [testCase.offline]; more: sheetModel.more }
                AppBarMiddle { parts: ["~ : bash"] }
                RunningControls { appBar: sheetBar; windows: sheetBar.windows; front: konsole }
                AppBarClock { id: sheetClock; locale: Qt.locale("de_DE"); now: new Date(2026, 11, 7, 12, 45) }
                AppBarButton { icon: "window"; text: "im hintergrund"; priority: 0 }
                AppBarButton { icon: "bell"; text: "meldungen"; count: 3; priority: 2 }
                AppBarButton { icon: "tune"; text: "steuerung"; priority: 1 }

                StatusWords { id: sheetModel }
            }

            SheetBar { width: 1400; y: 16; windows: [] }
            SheetBar { width: 1400; y: 96; windows: [konsole] }
            SheetBar { width: 1400; y: 176 }
            SheetBar { width: 760; y: 256 }
        }
    }

    function test_the_window_title_shows_as_tooltip_when_the_pointer_rests_on_the_control() {
        makeScene();
        const box = findChild(standing()[1], "box");
        mouseMove(testCase, 5, 5);
        mouseMove(box);
        tryCompare(Tips, "target", box, Tokens.durationTipDelay * 2);
        compare(Tips.text, "Downloads");
        mouseMove(testCase, 5, 5);
    }

    function test_each_shows_its_program_s_picture_icon_in_place_of_the_bar_s_glyph() {
        kate.icon = Qt.resolvedUrl("pictures/blue-32.png");
        try {
            makeScene();
            const control = standing()[2];
            const picture = findChild(control, "picture");
            verify(picture.visible, "the program's icon shows");
            tryCompare(picture, "status", Image.Ready);
            compare(picture.width, Geometry.appBarGlyph);
            verify(!findChild(control, "glyph").visible, "the bar's glyph gives way to it");
            verify(findChild(standing()[0], "glyph").visible, "a program without a picture icon keeps the glyph");
        } finally {
            kate.icon = "";
        }
    }

    function test_a_long_program_name_ends_at_the_control_s_padding() {
        konsole.app = "A program with a very long name that would never fit into one control of the bar";
        try {
            makeScene();
            const control = standing()[0];
            const label = findChild(control, "label");
            verify(label.truncated, "its name ends in an ellipsis");
            compare(label.mapToItem(control, label.width, 0).x, control.width - Geometry.appBarControlPadding);
        } finally {
            konsole.app = "Konsole";
        }
    }

    function test_a_control_keeps_its_program_s_name_and_width_while_it_fades_out() {
        makeScene();
        const leaving = standing()[2];
        const width = leaving.width;
        scene.windows = [konsole, dolphin];
        tryVerify(() => leaving.fading, 1000, "Kate fades out");
        compare(findChild(leaving, "label").text, "Kate");
        compare(leaving.width, width);
    }

    function test_a_window_that_comes_back_while_its_control_fades_out_keeps_its_control() {
        makeScene();
        const leaving = standing()[2];
        scene.windows = [firefox, konsole, dolphin];
        tryVerify(() => leaving.fading, 1000, "Kate fades out");
        scene.windows = [kate, firefox, konsole];
        tryVerify(() => names(standing()) === "Kate,Firefox,Konsole", 3000, `stands: ${names(standing())}`);
        settle();
        compare(names(standing()), "Kate,Firefox,Konsole");
        verify(runs().includes(leaving), "Kate keeps her control");
    }

    function test_under_reduced_motion_a_switch_and_a_window_dropping_out_stand_at_once() {
        Prefs.motion = "off";
        makeScene();
        const spy = createTemporaryObject(spyComponent, testCase, { target: bar, signalName: "glidingChanged" });
        scene.windows = [kate, konsole, dolphin];
        tryVerify(() => names(standing()) === "Kate,Konsole,Dolphin", 1000);
        scene.windows = [firefox, kate, konsole];
        tryVerify(() => runs().length === 3 && names(standing()) === "Firefox,Kate,Konsole", 1000, `stands: ${names(standing())}`);
        compare(spy.count, 0, "nothing glides");
    }

    // The window model re-sorts on every switch, and while it does the bar's list of windows can lack one for a moment.
    function test_a_window_missing_from_the_list_for_a_moment_keeps_its_control_standing() {
        makeScene();
        const staying = standing()[1];
        const spy = createTemporaryObject(spyComponent, testCase, { target: staying, signalName: "showingChanged" });
        scene.windows = [kate, konsole];
        scene.windows = [kate, konsole, dolphin];
        scene.front = kate;
        tryVerify(() => bar.gliding, 1000, "the controls glide");
        compare(staying.opacity, 1, "Dolphin does not fade");
        settle();
        compare(names(standing()), "Kate,Konsole,Dolphin");
        compare(spy.count, 0, "Dolphin neither went nor came");
    }

    // Its window is back before the bar has followed the list again: the control it had stays.
    function test_a_window_back_the_moment_its_control_has_faded_out_keeps_that_control() {
        makeScene();
        const leaving = standing()[2];
        createTemporaryObject(comebackComponent, testCase, { target: leaving, windows: [kate, konsole, dolphin] });
        scene.windows = [konsole, dolphin];
        tryVerify(() => leaving.fading, 1000, "Kate fades out");
        tryVerify(() => names(standing()) === "Kate,Konsole,Dolphin", 3000, `stands: ${names(standing())}`);
        settle();
        verify(runs().includes(leaving), "Kate keeps her control");
    }

    // A window is a row of the task model: on a re-sort the rows take other windows, one property at a time, before the
    // list hands them over in their new order.
    function test_rows_that_take_other_windows_during_a_re_sort_leave_every_control_standing() {
        makeScene();
        const spies = standing().map(control => createTemporaryObject(spyComponent, testCase, { target: control, signalName: "showingChanged" }));
        const rows = [konsole, dolphin];
        const was = rows.map(row => ({ uuid: row.uuid, app: row.app, title: row.title }));
        try {
            konsole.uuid = was[1].uuid;
            konsole.app = was[1].app;
            konsole.title = was[1].title;
            dolphin.uuid = was[0].uuid;
            dolphin.app = was[0].app;
            dolphin.title = was[0].title;
            scene.windows = [konsole, dolphin, kate];
            scene.front = konsole;
            tryVerify(() => bar.gliding, 1000, "the controls glide");
            verify(standing().every(control => control.opacity === 1), "nothing fades");
            settle();
            compare(names(standing()), "Dolphin,Konsole,Kate");
            compare(spies.map(spy => spy.count), [0, 0, 0], "no control went or came");
        } finally {
            rows.forEach((row, i) => Object.assign(row, was[i]));
        }
    }

    Component {
        id: lateWindowComponent

        FakeWindow {}
    }

    // Rows re-sorted by another screen's switch: this screen keeps its order, but each of its windows sits in another row.
    function test_rows_that_swap_windows_without_changing_this_screen_s_order_keep_names_and_presses_right() {
        makeScene();
        const rows = [konsole, dolphin];
        const was = rows.map(row => ({ uuid: row.uuid, app: row.app, title: row.title }));
        try {
            Object.assign(konsole, was[1]);
            Object.assign(dolphin, was[0]);
            scene.windows = [dolphin, konsole, kate];
            scene.front = dolphin;
            tryVerify(() => standing()[0].window === dolphin, 1000, "the first control reads its window's new row");
            settle();
            compare(names(standing()), "Konsole,Dolphin,Kate");
            compare(standing()[0].words, "Konsole, ~ : bash");
            const first = standing()[0];
            dolphin.activations = 0;
            konsole.activations = 0;
            dolphin.active = false;
            mouseClick(first, first.width / 2, first.height / 2);
            compare(dolphin.activations, 1, "the row now holding Konsole is asked");
            compare(konsole.activations, 0);
        } finally {
            rows.forEach((row, i) => Object.assign(row, was[i]));
        }
    }

    // A window that comes and is closed before the bar follows the list never stands.
    function test_a_window_closed_before_the_bar_follows_gets_no_control() {
        makeScene();
        const late = createTemporaryObject(lateWindowComponent, testCase, { uuid: "l", app: "Late", title: "brief" });
        scene.windows = [late, konsole, dolphin];
        late.destroy();
        scene.windows = [konsole, dolphin, kate];
        wait(50);
        settle();
        compare(names(standing()), "Konsole,Dolphin,Kate");
        verify(!runs().some(control => control.key === "l"), "no control for it");
    }

    // A standing window whose row goes away before the bar follows: its control fades out under its own name.
    function test_a_window_closed_while_it_stands_fades_out_under_its_name() {
        const late = createTemporaryObject(lateWindowComponent, testCase, { uuid: "l", app: "Late", title: "brief" });
        makeScene({ windows: [late, konsole, dolphin] });
        const control = standing()[0];
        compare(control.text, "Late");
        late.destroy();
        scene.windows = [konsole, dolphin, kate];
        let names_ = [];
        tryVerify(() => { if (!runs().includes(control)) return true; names_.push(findChild(control, "label").text); return false; }, 3000, "its control goes");
        verify(names_.every(name => name === "Late"), `its name while it went: ${[...new Set(names_)].join("|")}`);
        settle();
        compare(names(standing()), "Konsole,Dolphin,Kate");
    }

    // A press that lands while its row shows another window brings nothing forward.
    function test_a_press_on_a_control_whose_row_shows_another_window_does_nothing() {
        makeScene();
        const rows = [konsole, dolphin];
        const was = rows.map(row => ({ uuid: row.uuid, app: row.app, title: row.title }));
        try {
            Object.assign(konsole, was[1]);
            Object.assign(dolphin, was[0]);
            konsole.active = false;
            const first = standing()[0];
            verify(!first.inFront, "it no longer claims the front its row now holds for another window");
            first.click();
            compare(konsole.activations + konsole.minimisings + dolphin.activations + dolphin.minimisings, 0, "no window is asked");
        } finally {
            rows.forEach((row, i) => Object.assign(row, was[i]));
        }
    }

    // Quick switches among more windows than the bar shows: controls come and go while others still fade and glide.
    function test_quick_switches_among_four_windows_end_in_the_last_three_without_a_binding_loop() {
        makeScene();
        const turns = [[kate, konsole, dolphin], [firefox, kate, konsole], [dolphin, firefox, kate], [konsole, dolphin, firefox]];
        for (let i = 0; i < 12; i++) {
            scene.windows = turns[i % turns.length];
            wait(40 + 25 * (i % 3));
        }
        settle();
        compare(names(standing()), "Konsole,Dolphin,Firefox");
    }

    // While the rows take other windows, each control goes on naming its own window: no frame shows another's name.
    function test_rows_that_take_other_windows_during_a_re_sort_never_rename_a_control() {
        makeScene();
        const spies = standing().map(control => createTemporaryObject(spyComponent, testCase, { target: control, signalName: "textChanged" }));
        const rows = [konsole, dolphin];
        const was = rows.map(row => ({ uuid: row.uuid, app: row.app, title: row.title }));
        try {
            konsole.uuid = was[1].uuid;
            konsole.app = was[1].app;
            konsole.title = was[1].title;
            dolphin.uuid = was[0].uuid;
            dolphin.app = was[0].app;
            dolphin.title = was[0].title;
            compare(names(standing()), "Konsole,Dolphin,Kate", "before the list is handed over");
            scene.windows = [konsole, dolphin, kate];
            scene.front = konsole;
            tryVerify(() => bar.gliding, 1000, "the controls glide");
            settle();
            compare(names(standing()), "Dolphin,Konsole,Kate");
            compare(spies.map(spy => spy.count), [0, 0, 0], "no control was renamed");
        } finally {
            rows.forEach((row, i) => Object.assign(row, was[i]));
        }
    }
}
