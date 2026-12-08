pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import State
import "../shell"
import "ContactSheets.js" as ContactSheets

TestCase {
    id: testCase

    name: "RunningControls"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1400
    height: 400

    readonly property var offline: ({ key: "offline", word: "offline", status: "warning", name: "offline", reason: "" })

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

            width: 1400
            height: 120
            color: Tokens.color.bg

            AppBar {
                id: sceneBar

                y: scene.height - height
                width: scene.barWidth
                area: Qt.size(scene.barWidth, 400)
                centre: slot

                AppBarStatus { objectName: "words"; keys: ["offline"]; words: [testCase.offline]; more: model.more }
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

    function test_the_three_windows_used_last_stand_in_that_order_as_one_group_against_the_clock() {
        makeScene();
        compare(names(standing()), "Konsole,Dolphin,Kate");
        const group = standing();
        group.slice(1).forEach((control, i) => compare(control.x, group[i].x + group[i].width + bar.gap, `${control.text} stands space-xs after the one before`));
        const last = group[group.length - 1];
        compare(last.x + last.width + bar.gap, scene.clock.x, "the last one stands space-xs before the clock");
        compare(scene.clock.x, Math.round((bar.width - scene.clock.implicitWidth) / 2), "the clock stays in the centre");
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
        makeScene();
        const group = standing();
        const groupWidth = group[2].x + group[2].width - group[0].x;
        const words = findChild(bar, "words");
        // The leading side holds the words and the group with nothing to spare.
        const half = bar.padding + words.width + bar.gap + groupWidth + bar.gap + scene.clock.implicitWidth / 2;
        scene.barWidth = Math.ceil(2 * half);
        settle();
        verify(!scene.middle.visible || scene.middle.width < 1, `the middle has given all its room: ${scene.middle.width}`);
        compare(names(standing()), "Konsole,Dolphin,Kate", "every running thing still stands");
        scene.barWidth = Math.ceil(2 * (half - group[2].width / 2));
        settle();
        compare(names(standing()), "Konsole,Dolphin", "Kate, used longest ago, went first");
        scene.barWidth = Math.ceil(2 * (half - group[1].width - group[2].width + 10));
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
        makeScene({ barWidth: 600 });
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

    // The bar at 1400 and 760 px with three windows, the one in front first, in light and dark.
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
            height: 160
            color: Tokens.color.bg

            component SheetBar: AppBar {
                id: sheetBar

                area: Qt.size(width, 160)
                centre: sheetClock

                AppBarStatus { keys: ["offline"]; words: [testCase.offline]; more: sheetModel.more }
                AppBarMiddle { parts: ["~ : bash"] }
                RunningControls { appBar: sheetBar; windows: [konsole, dolphin, kate]; front: konsole }
                AppBarClock { id: sheetClock; locale: Qt.locale("de_DE"); now: new Date(2026, 11, 7, 12, 45) }
                AppBarButton { icon: "window"; text: "im hintergrund"; priority: 0 }
                AppBarButton { icon: "bell"; text: "meldungen"; count: 3; priority: 2 }
                AppBarButton { icon: "tune"; text: "steuerung"; priority: 1 }

                StatusWords { id: sheetModel }
            }

            SheetBar { width: 1400; y: 16 }
            SheetBar { width: 760; y: 96 }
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
