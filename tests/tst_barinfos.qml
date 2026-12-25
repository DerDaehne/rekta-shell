pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Readout
import Rekta
import "../shell"

// What the shell itself has to say in the middle of the bar: the running windows and the clock give way as one, and come
// back in a wave.
TestCase {
    id: testCase

    name: "BarInfos"
    visible: true
    when: windowShown
    width: 1500
    height: 300

    component FakeWindow: QtObject {
        property string uuid
        property string app
        property string title
        property string icon
        property bool active: false
        property bool minimized: false
        property int activations: 0

        function activate() {
            activations++;
        }

        function toggleMinimized() {
        }
    }

    FakeWindow { id: konsole; uuid: "k"; app: "Konsole"; title: "~ : bash" }
    FakeWindow { id: dolphin; uuid: "d"; app: "Dolphin"; title: "Downloads" }
    FakeWindow { id: kate; uuid: "t"; app: "Kate"; title: "week plan.md" }
    FakeWindow { id: firefox; uuid: "f"; app: "Firefox"; title: "Rekta Design" }

    // One bar of a screen, as the shell builds it.
    component Screen: AppBar {
        id: screenBar

        required property KeyReadout readout
        property var primaryScreen: screenBar
        property var windows: []
        readonly property alias clock: slot
        readonly property alias display: info
        readonly property alias middle: line
        readonly property alias bell: messages
        readonly property alias feed: link

        width: 1500
        area: Qt.size(width, 900)
        centre: slot
        centreReserve: info.room

        AppBarMiddle { id: line; parts: ["a line that says something"] }
        RunningControls {
            appBar: screenBar
            windows: screenBar.windows
            front: screenBar.windows[0] ?? null
        }
        AppBarClock { id: slot; locale: Qt.locale("de_DE"); now: new Date(2026, 11, 24, 14, 32) }
        AppBarDisplay { id: info; replaces: screenBar.unitItems }
        AppBarButton { id: messages; icon: "bell"; text: "meldungen"; priority: 2 }
        AppBarButton { icon: "tune"; text: "steuerung"; priority: 1 }

        ReadoutFeed {
            id: link

            readout: screenBar.readout
            display: info
            screen: screenBar
            primaryScreen: screenBar.primaryScreen
        }
    }

    Component {
        id: sceneComponent

        Rectangle {
            id: scene

            readonly property alias readout: model
            readonly property alias bar: first
            readonly property alias other: second

            width: 1500
            height: 200
            color: Tokens.color.bg

            KeyReadout {
                id: model

                volume: 0.4
                micVolume: 0.3
                track: "a song"
            }

            Screen { id: first; objectName: "first"; readout: model; y: 140 }
            Screen { id: second; objectName: "second"; readout: model; primaryScreen: first; y: 40 }
        }
    }

    Component {
        id: saidComponent

        SignalSpy {
            signalName: "announced"
        }
    }

    Component {
        id: clicksComponent

        SignalSpy {
            signalName: "clicked"
        }
    }

    property var scene
    property var bar
    property var display
    property var readout
    property var leaf
    readonly property var three: [konsole, dolphin, kate]

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop|Unable to assign/);
        Prefs.motion = "on";
        for (const window of [konsole, dolphin, kate, firefox])
            window.activations = 0;
    }

    function cleanup() {
        Prefs.motion = "system";
    }

    function makeScene(windows: var, barWidth = 1500) {
        scene = createTemporaryObject(sceneComponent, testCase);
        bar = scene.bar;
        display = bar.display;
        readout = scene.readout;
        leaf = findChild(display, "leaf");
        bar.width = barWidth;
        bar.windows = windows;
        settle();
    }

    function settle() {
        wait(0);
        tryVerify(() => bar.ready && !bar.settling && !bar.gliding && unit().every(part => (!part.held || !part.present) && part.opacity === part.standing), 3000);
    }

    // The windows and the clock that stand in the bar, front first.
    function unit(): var {
        return Array.from(bar.unitItems).filter(part => part.visible);
    }

    function runOutHold() {
        const hold = findChild(display, "hold");
        verify(hold.running, "the display stays for the hold");
        hold.stop();
        hold.triggered();
    }

    function showVolume() {
        readout.shortcutPressed("kmix", "increase_volume");
    }

    function showStanding() {
        showVolume();
        tryVerify(() => display.toDisplay && !leaf.running, 2000);
        tryVerify(() => !bar.gliding);
    }

    function stopAt(phase: real) {
        leaf.pause();
        display.phase = phase;
    }

    function standings(): var {
        return unit().map(part => part.standing);
    }

    // Opens a window, in front of the others or at that place, and hands out its control.
    function open(window: var, place = 0): var {
        const control = () => Array.from(bar.unitItems).find(part => part.text === window.app);
        bar.windows = bar.windows.slice(0, place).concat([window], bar.windows.slice(place));
        tryVerify(() => control() !== undefined, 1000);
        return control();
    }

    // Lets the change run to its end and looks at every step of its phase.
    function verifyNoJump(...parts) {
        // A window that has closed is gone, its standing with it.
        const stand = () => parts.map(part => part.standing ?? 0);
        const seen = [stand()];
        const record = () => seen.push(stand());
        display.phaseChanged.connect(record);
        runOn();
        display.phaseChanged.disconnect(record);
        verify(seen.length > 5, `premise: enough steps to see a jump: ${seen.length}`);
        const jumps = seen.slice(1).map((now, at) => Math.max(...now.map((standing, part) => Math.abs(standing - seen[at][part]))));
        verify(Math.max(...jumps) < 0.5, `no jump: ${seen.map(now => now.map(standing => standing.toFixed(2)).join("/"))}`);
    }

    function near(first: real, second: real): bool {
        return Math.abs(first - second) <= 1;
    }

    function unitCentre(): real {
        const parts = unit();
        const last = parts[parts.length - 1];
        return (parts[0].x + last.x + last.width) / 2;
    }

    function beside(): string {
        return [bar.middle.x, bar.middle.width, bar.bell.x, bar.bell.width].join(" ");
    }

    function test_the_windows_and_the_clock_leave_as_one_and_the_display_stands_in_the_middle_of_the_bar_data() {
        return [
            { tag: "no window", windows: [], width: 1500, stand: 1 },
            { tag: "one window", windows: [konsole], width: 1500, stand: 2 },
            { tag: "three windows", windows: three, width: 1500, stand: 4 },
            { tag: "one of three in more, as on a tall screen", windows: three, width: 0, stand: 3 }
        ];
    }

    // A bar just too narrow for all three windows.
    function narrowUntilOneIsInMore() {
        for (let width = 1200; width > 400 && unit().length > 3; width -= 10) {
            bar.width = width;
            settle();
        }
        compare(unit().length, 3, "premise: one window is in more");
    }

    function test_the_windows_and_the_clock_leave_as_one_and_the_display_stands_in_the_middle_of_the_bar(data) {
        makeScene(data.windows, data.width || 1500);
        if (data.width === 0)
            narrowUntilOneIsInMore();
        compare(unit().length, data.stand, "premise: so many stand in the bar");
        const places = unit().map(part => part.x).join(" ");
        showVolume();
        for (const phase of [0.1, 0.3, 0.5]) {
            stopAt(phase);
            verify(standings().every(standing => standing === standings()[0]), `all alike at ${phase}`);
            verify(standings()[0] < 1 && standings()[0] > 0);
        }
        leaf.resume();
        tryVerify(() => !leaf.running && !bar.gliding);
        verify(standings().every(standing => standing === 0), "gone");
        compare(display.opacity, 1);
        verify(near(display.x + display.width / 2, bar.width / 2), "in the middle of the bar");
        verify(near(unitCentre(), bar.width / 2), "where the unit stands too");
        compare(unit().map(part => part.x).join(" "), places, "the controls keep their places");
    }

    function test_beside_a_unit_wider_than_the_display_nothing_moves() {
        makeScene(three);
        verify(unitCentre() * 2 - 2 * unit()[0].x > display.implicitWidth + 200, "premise: the unit is the wider one");
        const before = beside();
        const seen = new Set();
        const record = () => seen.add(beside());
        display.phaseChanged.connect(record);
        showStanding();
        runOutHold();
        tryVerify(() => !display.toDisplay && !leaf.running, 2000);
        display.phaseChanged.disconnect(record);
        compare(Array.from(seen), [before]);
    }

    function test_a_display_wider_than_the_unit_moves_no_window_into_more_as_that_would_make_no_room() {
        makeScene([konsole], 700);
        readout.track = "a title that runs on and on and on and on and on and on and on";
        readout.mediaPressed("play");
        tryVerify(() => display.toDisplay && !leaf.running, 2000);
        verify(display.implicitWidth > unitCentre() * 2 - 2 * unit()[0].x, "premise: the display is the wider one");
        verify(bar.plan.moved.length > 0, "premise: the bar is full");
        const place = unit()[0];
        for (let width = 700; width >= 300; width -= 20) {
            bar.width = width;
            verify(!bar.plan.moved.includes(place), `the window stays at ${width}`);
        }
    }

    function test_the_unit_comes_back_in_a_wave_from_front_to_back_duration_greet_apart() {
        makeScene(three);
        showStanding();
        runOutHold();
        const step = Tokens.durationGreet / Tokens.durationModerate;
        compare(Tokens.durationGreet, 75);
        fuzzyCompare(leaf.duration, Tokens.durationModerate + 3 * Tokens.durationGreet, 0.5);
        const curve = { type: Easing.Bezier, bezierCurve: Tokens.easeIn };
        easeIn.easing = curve;
        for (const phase of [0.25, 0.5, 0.8, 1, 1.3]) {
            stopAt(phase);
            unit().forEach((part, at) => {
                const come = easeIn.easing.valueForProgress(Math.min(1, Math.max(0, (phase - at * step - 0.2) / 0.8)));
                fuzzyCompare(part.standing, come, 0.001, `part ${at} at ${phase}`);
                fuzzyCompare(part.lift, 1 - come, 0.001, `part ${at} rises from below at ${phase}`);
            });
        }
        leaf.resume();
        tryVerify(() => !leaf.running, 1000);
        verify(unit().every(part => part.standing === 1 && part.lift === 0 && part.opacity === 1));
        verify(!display.visible);
    }

    QtObject {
        id: easeIn

        property easingCurve easing
    }

    function test_a_window_in_more_takes_no_step_of_the_wave() {
        makeScene(three);
        narrowUntilOneIsInMore();
        showStanding();
        runOutHold();
        fuzzyCompare(leaf.duration, Tokens.durationModerate + (unit().length - 1) * Tokens.durationGreet, 0.5);
    }

    function test_a_press_on_a_window_or_the_clock_acts_before_during_and_after_and_brings_the_unit_back_at_once_data() {
        const moments = [
            { tag: "before", bring: () => {} },
            { tag: "while it leaves", bring: () => { showVolume(); stopAt(0.3); } },
            { tag: "while the display stands", bring: showStanding },
            { tag: "early in the wave", upper: true, bring: () => { showStanding(); runOutHold(); stopAt(0.1); } },
            { tag: "late in the wave", upper: true, bring: () => { showStanding(); runOutHold(); stopAt(1.1); } }
        ];
        return [].concat(...[0, 2, 3].map(part => moments.map(moment => Object.assign({}, moment, { tag: `part ${part} ${moment.tag}`, part }))));
    }

    function test_a_press_on_a_window_or_the_clock_acts_before_during_and_after_and_brings_the_unit_back_at_once(data) {
        makeScene(three);
        const part = unit()[data.part];
        const clicks = createTemporaryObject(clicksComponent, testCase, { target: part });
        // At the edge its content moves away from, as a place in the bar: a control that moved along would miss it.
        const at = part.mapToItem(bar, part.width / 2, data.upper ? 2 : part.height - 2);
        data.bring();
        mousePress(bar, at.x, at.y);
        verify(!display.shown, "the press alone wants the unit back");
        mouseRelease(bar, at.x, at.y);
        compare(clicks.count, 1);
        if (data.part < 3)
            compare(three[data.part].activations, 1);
        if (leaf.running)
            leaf.resume();
        tryVerify(() => !display.toDisplay && !leaf.running, 1500);
        verify(unit().every(control => control.opacity === 1));
    }

    function test_the_focus_stays_on_its_button_and_the_keyboard_presses_it_through_the_display() {
        makeScene(three);
        const second = unit()[1];
        second.forceActiveFocus();
        showStanding();
        verify(second.activeFocus);
        keyClick(Qt.Key_Return);
        compare(dolphin.activations, 1);
        verify(!display.shown);
        tryVerify(() => !display.toDisplay && !leaf.running, 2000);
        verify(second.activeFocus);
    }

    // What shows of every part and where it stands, the display last.
    function stands(): var {
        return unit().concat(display).map(part => [part.standing, part.lift]);
    }

    function verifyUnmoved(before: var) {
        stands().forEach(([standing, lift], at) => {
            fuzzyCompare(standing, before[at][0], 1e-6, `part ${at} shows as much as before`);
            fuzzyCompare(lift, before[at][1], 1e-6, `part ${at} stands where it stood`);
        });
    }

    // Lets the change run on until it rests, and returns how much of the display each step showed.
    function runOn(): var {
        const seen = [display.standing];
        const record = () => seen.push(display.standing);
        display.phaseChanged.connect(record);
        leaf.resume();
        tryVerify(() => !leaf.running, 2000);
        display.phaseChanged.disconnect(record);
        return seen;
    }

    function verifyOnlyGrows(seen: var) {
        verify(seen.every((value, at) => at === 0 || value >= seen[at - 1]), `it only grows: ${seen}`);
        verify(seen[seen.length - 1] === 1, `it stands whole: ${seen}`);
    }

    function test_a_key_early_in_the_wave_turns_it_round_from_where_everything_stands_data() {
        return [{ tag: "at the start", phase: 0.1 }, { tag: "with the first window partly in", phase: 0.45 }];
    }

    function test_a_key_early_in_the_wave_turns_it_round_from_where_everything_stands(data) {
        makeScene(three);
        showStanding();
        runOutHold();
        stopAt(data.phase);
        const before = stands();
        verify(display.standing > 0 && display.standing < 1, "premise: the display is on its way out");
        showVolume();
        verify(display.toDisplay && leaf.running, "at once");
        leaf.pause();
        verifyUnmoved(before);
        display.phase = data.phase - 0.05;
        verify(display.standing > before[4][0], "the display grows from the next step on");
        verify(unit().every((part, at) => part.standing <= before[at][0]), "no window or clock comes on");
        fuzzyCompare(leaf.duration, data.phase * Tokens.durationModerate, 1, "as fast as it came");
        display.phase = data.phase;
        verifyOnlyGrows(runOn());
        compare(display.lift, 0);
        verify(standings().every(standing => standing === 0));
    }

    function test_a_key_late_in_the_wave_sends_the_unit_away_from_where_it_stands_also_what_has_not_come_yet() {
        makeScene(three);
        showStanding();
        runOutHold();
        stopAt(0.65);
        const before = stands();
        verify(before[0][0] > 0.1 && before[0][0] < 0.9 && before[3][0] === 0, `premise: the clock has not come yet: ${before}`);
        showVolume();
        verify(display.toDisplay && leaf.running, "at once");
        leaf.pause();
        stands().slice(0, 4).forEach(([standing, lift], at) => {
            fuzzyCompare(standing, before[at][0], 1e-6, `part ${at} sets out from what shows of it`);
            fuzzyCompare(lift, before[at][1], 1e-6, `part ${at} sets out from where it stands`);
        });
        stopAt(0.3);
        verify(unit().every((part, at) => part.standing <= before[at][0] && part.lift < before[at][1]), "and leaves upwards");
        compare(unit()[3].standing, 0, "the clock stays unseen");
        runOn();
        compare(display.standing, 1);
        verify(standings().every(standing => standing === 0));
    }

    function test_a_press_while_the_unit_still_leaves_turns_the_unit_round_from_where_it_stands() {
        makeScene(three);
        showVolume();
        stopAt(0.4);
        const before = stands();
        verify(before[0][0] > 0 && before[0][0] < 1, "premise: the unit is on its way out");
        display.leave();
        verify(!display.toDisplay && leaf.running, "at once");
        leaf.pause();
        verifyUnmoved(before);
        display.phase = 0.3;
        verify(unit().every((part, at) => part.standing > before[at][0]), "the whole unit comes back");
        verify(display.standing < before[4][0]);
        runOn();
        verify(unit().every(part => part.standing === 1 && part.lift === 0));
        verify(!display.visible);
    }

    function test_a_display_cut_short_and_called_back_goes_on_to_stand_whole() {
        makeScene(three);
        showVolume();
        stopAt(0.65);
        const seen = display.standing;
        verify(seen > 0.1 && seen < 0.9, "premise: partly in");
        display.leave();
        stopAt(0.3);
        showVolume();
        verifyOnlyGrows(runOn());
        compare(display.lift, 0);
        verify(standings().every(standing => standing === 0));
    }

    function test_a_wave_cut_short_and_called_back_goes_on_until_every_part_stands_whole() {
        makeScene(three);
        showStanding();
        runOutHold();
        stopAt(0.65);
        const before = stands();
        verify(before[0][0] > 0 && before[0][0] < 1 && before[3][0] === 0, "premise: partly in");
        showVolume();
        stopAt(0.3);
        display.leave();
        const first = [];
        const record = () => first.push(unit()[0].standing);
        display.phaseChanged.connect(record);
        runOn();
        display.phaseChanged.disconnect(record);
        verify(first.every((value, at) => at === 0 || value >= first[at - 1]), `the first only comes on: ${first}`);
        verify(unit().every(part => part.standing === 1 && part.lift === 0));
        verify(!display.visible);
    }

    function test_a_wave_called_back_goes_on_from_where_it_was_cut_short() {
        makeScene(three);
        showStanding();
        runOutHold();
        stopAt(0.65);
        const clock = unit()[3];
        compare(clock.standing, 0, "premise: the clock has not come yet");
        showVolume();
        stopAt(0.1);
        display.leave();
        verifyNoJump(clock);
        compare(clock.standing, 1);
    }

    function test_a_window_that_comes_in_front_in_the_wave_goes_with_the_next_one_behind_it() {
        makeScene([konsole, dolphin]);
        showStanding();
        runOutHold();
        stopAt(0.2);
        const comer = open(firefox);
        stopAt(0.7);
        const next = Array.from(bar.unitItems).find(part => part.text === "Konsole");
        verify(next.standing > 0, "premise: the next one is on its way");
        compare(comer.standing, next.standing);
    }

    function test_a_window_that_comes_in_the_wave_goes_and_comes_without_a_jump_as_keys_turn_it_round() {
        makeScene([konsole, dolphin]);
        showStanding();
        runOutHold();
        stopAt(0.2);
        const comer = open(firefox);
        tryVerify(() => comer.visible, 1000, "premise: it joins the wave");
        stopAt(0.5);
        showVolume();
        verifyNoJump(comer);
        compare(comer.standing, 0);
        display.leave();
        verifyNoJump(comer);
        compare(comer.standing, 1);
    }

    function test_a_window_that_comes_after_a_key_cut_the_wave_short_goes_on_with_the_wave_without_a_jump() {
        makeScene([konsole, dolphin]);
        showStanding();
        runOutHold();
        stopAt(0.65);
        showVolume();
        stopAt(0.3);
        const comer = open(firefox, 2);
        display.leave();
        compare(comer.standing, bar.clock.standing, "it goes with the clock behind it");
        verifyNoJump(comer);
        compare(comer.standing, 1);
    }

    function test_a_window_that_closes_in_the_wave_goes_without_a_jump_as_a_key_turns_it_round() {
        makeScene(three);
        showStanding();
        runOutHold();
        stopAt(0.5);
        const closing = unit()[0];
        const next = unit()[1];
        verify(closing.standing > 0.1, "premise: partly in");
        bar.windows = [dolphin, kate];
        showVolume();
        verifyNoJump(closing, next);
        compare(next.standing, 0);
        display.leave();
        verifyNoJump(next);
        verify(standings().every(standing => standing === 1));
    }

    function test_a_window_that_comes_after_motion_is_back_on_leaves_the_clock_in_its_place() {
        makeScene(three);
        Prefs.motion = "off";
        showVolume();
        runOutHold();
        tryVerify(() => !leaf.running && !display.toDisplay, 1000, "premise: the unit is back");
        Prefs.motion = "on";
        open(firefox);
        verify(standings().every(standing => standing === 1), `all stand whole: ${standings()}`);
    }

    function test_two_turns_in_one_change_end_where_the_last_one_wants() {
        makeScene(three);
        showVolume();
        stopAt(0.4);
        display.leave();
        stopAt(0.3);
        const before = stands();
        showVolume();
        leaf.pause();
        verifyUnmoved(before);
        verifyOnlyGrows(runOn());
        verify(standings().every(standing => standing === 0));
    }

    function test_quick_other_infos_replace_each_other_and_none_queues_up() {
        makeScene(three);
        showStanding();
        const content = findChild(display, "content");
        const parting = () => Array.from(content.children).filter(face => face.objectName === "parting");
        readout.arrangementTold("arrangement-columns", "alle nebeneinander", null);
        compare(content.info.text, "alle nebeneinander", "the newest shows at once");
        compare(parting().map(face => face.valueText), ["40%"]);
        const current = findChild(content, "current");
        tryVerify(() => current.opacity > 0.1 && current.opacity < 0.9, 1000);
        const seen = current.opacity;
        const stood = current.lift;
        readout.quietSet(true);
        compare(content.info.text, "nicht stören an");
        compare(parting().length, 2, "each leaves from where it stood");
        fuzzyCompare(parting()[1].opacity, seen, 0.001);
        fuzzyCompare(parting()[1].lift, stood, 0.001);
        compare(current.opacity, 0);
        verify(display.toDisplay && !leaf.running, "the unit does not come back in between");
        tryVerify(() => parting().length === 0 && current.opacity === 1, 1500);
        compare(content.info.text, "nicht stören an");
        const hold = findChild(display, "hold");
        compare(hold.interval, 1500);
        verify(hold.running, "the hold runs from the last one");
        runOutHold();
        tryVerify(() => !display.toDisplay && !leaf.running, 2000);
        verify(!display.shown);
    }

    function test_the_same_thing_changes_its_value_in_place() {
        makeScene(three);
        readout.arrangementTold("arrangement-columns", "alle nebeneinander", null);
        tryVerify(() => display.toDisplay && !leaf.running, 2000);
        readout.arrangementTold("arrangement-left", "eins groß links", null);
        const content = findChild(display, "content");
        compare(content.info.icon, "arrangement-left");
        compare(findChild(content, "parting"), null);
        compare(findChild(content, "current").opacity, 1);
    }

    function test_another_info_that_comes_while_the_display_leaves_leafs_in_as_the_display_turns_round() {
        makeScene(three);
        showStanding();
        runOutHold();
        stopAt(0.2);
        const before = display.standing;
        verify(before > 0 && before < 1, "premise: the display is on its way out");
        readout.quietSet(false);
        const content = findChild(display, "content");
        compare(content.info.text, "nicht stören aus", "the answer is there at once");
        compare(findChild(content, "parting").valueText, "40%", "what stood there leaves");
        fuzzyCompare(display.standing, before, 0.1);
        verifyOnlyGrows(runOn());
    }

    function test_nothing_leafs_in_a_display_nobody_sees_yet() {
        makeScene(three);
        showVolume();
        stopAt(0.1);
        compare(display.standing, 0, "premise: unseen");
        readout.quietSet(true);
        const content = findChild(display, "content");
        compare(content.info.text, "nicht stören an");
        compare(findChild(content, "parting"), null);
        compare(findChild(content, "current").opacity, 1);
    }

    function test_each_info_starts_the_time_anew() {
        makeScene(three);
        showStanding();
        const hold = findChild(display, "hold");
        hold.interval = 1000;
        hold.restart();
        wait(600);
        showVolume();
        wait(600);
        verify(display.shown, "1000 ms have not passed since the last one");
        tryVerify(() => !display.shown, 1000);
    }

    function test_a_press_while_the_display_rises_takes_it_away_from_where_it_stands() {
        makeScene(three);
        showVolume();
        stopAt(0.65);
        const seen = display.standing;
        const stood = display.lift;
        verify(seen > 0.1 && seen < 0.9, "premise: partly in");
        display.leave();
        stopAt(0);
        fuzzyCompare(display.standing, seen, 1e-6);
        fuzzyCompare(display.lift, stood, 1e-6);
        stopAt(0.3);
        verify(display.standing < seen && display.lift < stood, "and leaves upwards");
    }

    function test_the_focus_leaving_the_unit_lets_the_display_stay() {
        makeScene(three);
        unit()[0].forceActiveFocus();
        showStanding();
        bar.bell.forceActiveFocus();
        verify(!unit()[0].activeFocus);
        verify(display.shown);
    }

    function test_the_focus_moving_on_to_another_button_brings_the_unit_back() {
        makeScene(three);
        unit()[0].forceActiveFocus();
        showStanding();
        verify(display.shown, "the focus that was there before leaves the display alone");
        keyClick(Qt.Key_Tab);
        verify(unit()[1].activeFocus);
        verify(!display.shown && !display.toDisplay, "at once, so that its ring is seen");
        tryVerify(() => !leaf.running && unit()[1].opacity === 1, 2000);
    }

    function test_windows_that_come_go_or_change_places_meanwhile_stand_right_after_the_wave() {
        makeScene(three);
        showStanding();
        bar.windows = [firefox, kate, konsole];
        tryVerify(() => unit().some(part => part.text === "Firefox" && !part.held), 3000);
        tryVerify(() => !unit().some(part => part.text === "Dolphin"), 3000);
        settle();
        verify(standings().every(standing => standing === 0), "all of it unseen");
        const places = unit().map(part => part.x);
        runOutHold();
        const moved = [];
        const record = () => moved.push(unit().map(part => part.x).join(" "));
        display.phaseChanged.connect(record);
        tryVerify(() => !display.toDisplay && !leaf.running, 2000);
        display.phaseChanged.disconnect(record);
        compare(unit().map(part => part.text).slice(0, 3), ["Firefox", "Kate", "Konsole"]);
        verify(moved.every(place => place === places.join(" ")), "nothing moves sideways as it comes back");
        verify(unit().every(part => part.opacity === 1));
    }

    function test_a_window_that_comes_during_the_wave_shifts_no_step_of_the_others() {
        makeScene([konsole, dolphin]);
        showStanding();
        runOutHold();
        stopAt(0.6);
        const before = unit().map(part => part.standing);
        verify(before[0] > 0 && before[0] < 1, "premise: the first is on its way");
        bar.windows = [firefox, konsole, dolphin];
        wait(0);
        const others = Array.from(bar.unitItems).filter(part => part.text !== "Firefox");
        compare(others.map(part => part.standing), before);
        leaf.resume();
        settle();
        tryVerify(() => unit().length === 4 && unit().every(part => part.opacity === 1), 3000);
    }

    function test_an_info_about_another_screen_shows_there_alone_and_is_said_once() {
        makeScene(three);
        const here = createTemporaryObject(saidComponent, testCase, { target: display });
        const there = createTemporaryObject(saidComponent, testCase, { target: scene.other.display });
        readout.arrangementTold("arrangement-top", "eins groß oben", scene.other);
        verify(!display.shown);
        verify(scene.other.display.shown);
        compare(there.signalArguments.map(args => args[0]), ["anordnung, eins groß oben"]);
        compare(here.count, 0);
        readout.quietSet(true);
        verify(!scene.other.display.shown, "the one it replaces leaves");
        compare(scene.other.display.info.text, "eins groß oben", "as what it was");
        verify(display.shown);
        compare(here.signalArguments.map(args => args[0]), ["meldungen, nicht stören an"]);
        compare(there.count, 1);
    }

    function test_a_screen_that_has_gone_leaves_its_info_to_the_primary_one() {
        makeScene([]);
        const gone = createTemporaryObject(saidComponent, testCase);
        readout.arrangementTold("window", "kacheln ist aus", gone);
        verify(!display.shown);
        gone.destroy();
        wait(0);
        showVolume();
        verify(display.shown);
    }

    function test_under_reduced_motion_unit_and_display_change_at_once_and_the_display_still_stays_its_time() {
        Prefs.motion = "off";
        makeScene(three);
        showVolume();
        verify(!leaf.running);
        compare(display.opacity, 1);
        verify(standings().every(standing => standing === 0));
        readout.quietSet(true);
        const content = findChild(display, "content");
        compare(findChild(content, "parting"), null, "the second info leafs in no longer");
        compare(findChild(content, "current").opacity, 1);
        const hold = findChild(display, "hold");
        compare(hold.interval, 1500);
        verify(hold.running && display.shown);
        runOutHold();
        verify(!leaf.running);
        verify(!display.visible);
        verify(unit().every(part => part.opacity === 1 && part.lift === 0));
    }
}
