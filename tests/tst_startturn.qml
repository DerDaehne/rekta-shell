pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import Start
import "Landing.js" as Landing

// How the Start's parts move, in figures of their own: they rise in waves from front to back as it opens, sink away
// together as it closes, and between its places the one page wipes out and the other in. The Start here has room for its
// four sections side by side unless a test says otherwise.
TestCase {
    id: testCase

    name: "StartTurn"
    visible: true
    when: windowShown
    width: 3000
    height: 900

    readonly property var easeLanding: [0.1, 0.9, 0.2, 1]
    readonly property var easeOut: [0.4, 0, 0.5, 1]

    function fakeApp(name: string): var {
        return {
            id: `org.example.${name}`,
            name: name,
            icon: "",
            columns: 1,
            rows: 1,
            launch: () => {}
        };
    }

    function fakeWindow(title: string, lastActivated: int): var {
        return {
            uuid: title,
            title: title,
            icon: "",
            lastActivated: lastActivated,
            stackingOrder: 0,
            active: false,
            minimized: false,
            activate: () => {}
        };
    }

    Component {
        id: startComponent

        StartPlace {
            width: 2200
            height: testCase.height
            windows: [testCase.fakeWindow("notes", 2), testCase.fakeWindow("mail", 1)]
            pinned: [testCase.fakeApp("systemsettings"), testCase.fakeApp("dolphin"), testCase.fakeApp("konsole")]
            // Each letter has enough apps for a section of its own.
            apps: [].concat(...["a", "b", "c", "d", "e", "f"].map(letter => Array.from({
                        length: 8
                    }, (_, k) => testCase.fakeApp(`${letter}${k}`))))
        }
    }

    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var start
    property var turner

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "on";
        start = createTemporaryObject(startComponent, testCase);
        turner = findChild(start, "turn");
    }

    function cleanup() {
        turner.finish();
        Prefs.motion = "system";
    }

    function named(name: string): var {
        return findChild(start, name);
    }

    // What moves for a section is all it holds, heading and tiles.
    function part(name: string): var {
        const item = named(name);
        return item.scroller ?? item;
    }

    function openNow() {
        Prefs.motion = "off";
        start.open();
        Prefs.motion = "on";
        waitForRendering(start);
    }

    function openHeld() {
        start.open();
        turner.paused = true;
    }

    function closeHeld() {
        openNow();
        start.close(null);
        turner.paused = true;
    }

    function changeHeld(index: int) {
        named("pivot").select(index);
        turner.paused = true;
    }

    function shiftOf(item: Item): point {
        const shift = Array.from(item.transform).find(transform => (transform as Translate) !== null) as Translate;
        return Qt.point(shift?.x ?? 0, shift?.y ?? 0);
    }

    function pinnedTiles(): var {
        return findChild(named("pinned"), "grid").children.filter(item => (item as Tile) !== null);
    }

    function letterSections(): var {
        return named("appsPanorama").sectionItems().filter(section => section.mapToItem(start, 0, 0).x < start.width).map(section => section.scroller);
    }

    function verifyAt(item: Item, time: real, x: real, y: real, opacity: real) {
        turner.elapsed = time;
        const name = `${item.objectName || item} at ${time} ms`;
        const shift = shiftOf(item);
        verify(Math.abs(shift.x - x) < 0.3 && Math.abs(shift.y - y) < 0.3, `${name}: ${shift.x} ${shift.y} instead of ${x} ${y}`);
        verify(Math.abs(item.opacity - opacity) < 0.02, `${name}: ${item.opacity} instead of ${opacity}`);
    }

    // `item` waits `x`, `y` px away and clear until `at`, then comes over 600 ms and is whole after 250.
    function verifyArrives(item: Item, at: real, x: real, y: real) {
        verifyAt(item, 0, x, y, 0);
        verifyAt(item, at, x, y, 0);
        for (const time of [30, 125, 250, 400]) {
            const left = 1 - Landing.at(time / 600, easeLanding);
            verifyAt(item, at + time, x * left, y * left, Landing.at(Math.min(1, time / 250), easeLanding));
        }
        turner.elapsed = at + 595;
        verify(turner.turning.some(part => part.item === item), `${item.objectName} has not landed at 595 ms`);
        turner.elapsed = at + 600;
        verify(!turner.turning.some(part => part.item === item), `${item.objectName} landed at 600 ms`);
        verifyAt(item, at + 600, 0, 0, 1);
    }

    // `item` goes `x`, `y` px from `at` on and is gone 150 ms later.
    function verifyLeaves(item: Item, at: real, x: real, y: real) {
        verifyAt(item, at, 0, 0, 1);
        for (const time of [50, 100, 140]) {
            const way = Landing.at(time / 150, easeOut);
            verifyAt(item, at + time, x * way, y * way, 1 - way);
        }
    }

    function test_opening_every_part_rises_from_front_to_back_in_waves_of_75_ms_data() {
        return [
            { tag: "the pivot", part: "pivot", at: 0 },
            { tag: "the running windows, first", part: "running", at: 0 },
            { tag: "the pinned apps, second", part: "pinned", at: 75 },
            { tag: "today, third", part: "today", at: 150 },
            { tag: "the search field with the third", part: "searchField", at: 150 },
            { tag: "recent, fourth", part: "recent", at: 225 }
        ];
    }

    function test_opening_every_part_rises_from_front_to_back_in_waves_of_75_ms(data) {
        openHeld();
        verifyArrives(part(data.part), data.at, 0, 32);
    }

    function test_opening_the_strip_of_sections_comes_with_the_third_wave() {
        start.width = 1300;
        openHeld();
        verify(named("sectionStrip").visible, "premise: a section reaches out of the window");
        verifyArrives(part("sectionStrip"), 150, 0, 32);
    }

    function test_without_windows_the_pinned_apps_stand_first_and_come_first() {
        start.windows = [];
        openHeld();
        verifyArrives(part("pinned"), 0, 0, 32);
        start.close(null);
        turner.finish();
    }

    function test_without_windows_what_follows_the_pinned_apps_moves_up_a_wave() {
        start.windows = [];
        openHeld();
        verifyArrives(part("today"), 75, 0, 32);
    }

    function makeNarrow() {
        start.width = 600;
        start.height = 1600;
    }

    function verifyShowsAsTheTitle(item: Item) {
        const title = part("pivot");
        verify(title.opacity > 0.1 && title.opacity < 0.99, `premise: ${title.opacity}`);
        compare([shiftOf(item).y, item.opacity], [shiftOf(title).y, title.opacity]);
    }

    function test_a_narrow_start_comes_from_top_to_bottom() {
        makeNarrow();
        openHeld();
        verify(named("pinned").mapToItem(start, 0, 0).y > named("running").mapToItem(start, 0, 0).y, "premise: stacked");
        const at = name => turner.arrivingTurns.find(turn => turn.part.item === part(name))?.at ?? name;
        compare(["pivot", "running", "pinned", "today", "searchField"].map(at), [0, 0, 75, 150, 0]);
    }

    function test_in_a_narrow_start_the_search_field_rises_with_the_title_above_it() {
        makeNarrow();
        openHeld();
        verifyArrives(part("searchField"), 0, 0, 32);
    }

    function test_in_a_narrow_start_the_strip_of_sections_still_comes_with_the_third_wave() {
        makeNarrow();
        start.height = 700;
        openHeld();
        verify(named("sectionStrip").visible, "premise");
        verifyArrives(part("sectionStrip"), 150, 0, 32);
    }

    function test_back_to_a_narrow_start_the_search_field_comes_first_from_the_left() {
        makeNarrow();
        openNow();
        Prefs.motion = "off";
        named("pivot").select(1);
        Prefs.motion = "on";
        changeHeld(0);
        turner.elapsed = 150;
        verifyAt(part("searchField"), 150, -32, 0, 0);
        verifyAt(part("searchField"), 250, -32 * (1 - Landing.at(100 / 600, easeLanding)), 0, Landing.at(100 / 250, easeLanding));
    }

    function test_turned_round_twice_on_its_way_the_search_field_of_a_narrow_start_stays_with_the_title() {
        makeNarrow();
        openHeld();
        const field = part("searchField");
        turner.elapsed = 40;
        verifyShowsAsTheTitle(field);
        start.close(null);
        turner.paused = true;
        turner.elapsed = 20;
        verifyShowsAsTheTitle(field);
        start.toggle();
        turner.paused = true;
        turner.elapsed = 20;
        verifyShowsAsTheTitle(field);
    }

    function test_a_finger_takes_the_search_field_of_a_narrow_start_along_with_the_title_and_back() {
        makeNarrow();
        for (const share of [0.04, 0.08, 0.04]) {
            start.followFinger(start.screenHeight / 2 * share);
            verifyShowsAsTheTitle(part("searchField"));
        }
    }

    function test_the_start_moves_from_its_first_frame_and_stands_825_ms_after_meta() {
        start.open();
        verify(turner.running);
        verify(named("body").visible);
        turner.paused = true;
        turner.elapsed = 1000 / 240;
        verify(shiftOf(part("pivot")).y < 32 && part("pivot").opacity > 0);
        turner.elapsed = 824;
        compare(start.phase, "opening");
        turner.elapsed = 825;
        compare(start.phase, "open");
    }

    function test_a_section_moves_as_one_so_its_tiles_keep_still_in_it() {
        openHeld();
        turner.elapsed = 100;
        for (const tile of pinnedTiles()) {
            compare(shiftOf(tile), Qt.point(0, 0));
            compare(tile.opacity, 1);
        }
        compare(turner.turning.length, 6, "the pivot, the search field and four sections");
    }

    // Two boxes {x, y, width, height} overlap by more than a rounding error.
    function overlap(a: rect, b: rect): bool {
        const apart = 0.5;
        return a.x + a.width > b.x + apart && b.x + b.width > a.x + apart && a.y + a.height > b.y + apart && b.y + b.height > a.y + apart;
    }

    function test_opening_a_stacked_start_no_section_ever_rises_through_the_one_above_it() {
        makeNarrow();
        openHeld();
        const sections = named("panorama").sectionItems().filter(section => turner.arrivingTurns.some(turn => turn.part.item === section.scroller));
        const boxes = () => sections.map(section => section.scroller.mapToItem(start, Qt.rect(0, 0, section.width, section.height)));
        for (let time = 0; time < 825; time += 1000 / 60) {
            turner.elapsed = time;
            const drawn = boxes();
            for (let k = 1; k < drawn.length; k++)
                verify(!overlap(drawn[k - 1], drawn[k]), `${sections[k].objectName} at ${time} ms`);
        }
    }

    function test_closing_every_part_sinks_16_px_and_fades_at_once_in_150_ms_data() {
        return ["pivot", "searchField", "running", "pinned", "today", "recent"].map(part => ({
                    tag: part,
                    part: part
                }));
    }

    function test_closing_every_part_sinks_16_px_and_fades_at_once_in_150_ms(data) {
        closeHeld();
        verifyLeaves(part(data.part), 0, 0, 16);
        turner.elapsed = 149;
        verify(named("body").visible);
        turner.elapsed = 150;
        verify(!named("body").visible);
        compare(start.phase, "closing", "the glass still goes");
    }

    function test_closing_the_windows_and_the_keyboard_go_in_the_same_moment_as_the_parts() {
        closeHeld();
        verify(!start.holdsKeyboard, "KWin brings the windows forward as the surface lets the keyboard go");
        verify(named("glassOut").running);
        turner.paused = false;
        tryCompare(start, "phase", "closed", 1000);
    }

    // As the Start steps aside for an app started elsewhere.
    function test_left_forward_without_a_tile_the_start_goes_as_it_closes_back() {
        openNow();
        start.leave({
            back: false,
            pressed: null
        });
        turner.paused = true;
        verifyLeaves(part("pinned"), 0, 0, 16);
    }

    function test_a_pressed_tile_sinks_first_and_leaves_a_wave_after_everything_else_or_once_it_has_sunk() {
        openNow();
        const [first, pressed, last] = pinnedTiles();
        pressed.activated();
        turner.paused = true;
        const own = turner.leavingTurns.find(turn => turn.part.item === pressed);
        verify(own.at >= 95 && own.at <= 100, `it sinks for 100 ms: ${own.at}`);
        verifyLeaves(first, 0, 0, 16);
        verifyLeaves(last, 0, 0, 16);
        verifyLeaves(part("today"), 0, 0, 16);
        verifyLeaves(pressed, own.at, 0, 16);
        verify(turner.leavingTurns.every(turn => turn === own || turn.at === 0));
    }

    function test_a_tile_pressed_after_the_leaving_start_was_called_back_sinks_first_and_goes_last_too_data() {
        return [{ tag: "the same tile", tile: 1 }, { tag: "another tile", tile: 2 }];
    }

    function test_a_tile_pressed_after_the_leaving_start_was_called_back_sinks_first_and_goes_last_too(data) {
        openNow();
        mouseClick(pinnedTiles()[1]);
        turner.paused = true;
        turner.elapsed = 60;
        start.toggle();
        compare(start.phase, "opening", "premise: called back");
        turner.paused = true;
        turner.elapsed = 40;
        const pressed = pinnedTiles()[data.tile];
        mouseClick(pressed);
        turner.paused = true;
        const own = turner.leavingTurns.find(turn => turn.part.item === pressed);
        verify(own?.at >= 75 && own.at <= 100, `a beat later, once it has sunk: ${own?.at}`);
        verify(turner.leavingTurns.length > 5 && turner.leavingTurns.every(turn => turn === own || turn.at === 0));
        verify(turner.leavingTurns.every(turn => turn === own || turn.at + turn.duration < own.at + own.duration));
        verify(pressed.pressed);
    }

    function test_a_press_while_the_start_comes_takes_every_part_down_from_where_it_shows() {
        openHeld();
        turner.elapsed = 125;
        const pressed = pinnedTiles()[2];
        const pinned = part("pinned");
        const today = part("today");
        const stood = [shiftOf(pinned).y, pinned.opacity];
        verify(stood[0] > 1 && stood[1] > 0.1 && stood[1] < 1, `premise: ${stood}`);
        compare(today.opacity, 0, "premise: not there yet");
        mouseClick(pressed);
        turner.paused = true;
        turner.elapsed = 0;
        compare(pinned.opacity, 1, "its tiles carry on for it");
        compare([shiftOf(pressed).y, pressed.opacity], stood);
        compare([shiftOf(pinnedTiles()[0]).y, pinnedTiles()[0].opacity], stood);
        turner.elapsed = 60;
        compare(today.opacity, 0, "what had not come does not show on the way out");
    }

    function test_escape_while_the_start_comes_takes_each_part_down_from_where_it_shows_and_never_up() {
        openHeld();
        turner.elapsed = 125;
        const parts = ["pivot", "running", "pinned", "today", "recent"].map(part);
        const pose = item => [shiftOf(item).y, item.opacity];
        const stood = parts.map(pose);
        start.toggle();
        turner.paused = true;
        turner.elapsed = 0;
        compare(parts.map(pose), stood, "without a jump");
        let before = stood;
        for (let time = 10; time < 150; time += 10) {
            turner.elapsed = time;
            const now = parts.map(pose);
            now.forEach(([lift, fade], k) => verify(lift >= before[k][0] && fade <= before[k][1], `${parts[k].objectName} at ${time} ms: ${lift} ${fade}`));
            before = now;
        }
        compare(start.phase, "closing");
    }

    function test_meta_while_the_start_goes_brings_each_part_up_from_where_it_shows() {
        closeHeld();
        turner.elapsed = 75;
        const pinned = part("pinned");
        const stood = [shiftOf(pinned).y, pinned.opacity];
        verify(stood[1] > 0.1 && stood[1] < 0.9, `premise: ${stood}`);
        start.toggle();
        compare(start.phase, "opening");
        verify(start.holdsKeyboard);
        verify(!named("glassOut").running);
        turner.paused = true;
        turner.elapsed = 0;
        compare([shiftOf(pinned).y, pinned.opacity], stood, "without a jump");
        turner.elapsed = 20;
        verify(shiftOf(pinned).y < stood[0] && pinned.opacity > stood[1], "on at once, no wave waits");
        turner.paused = false;
        tryCompare(start, "phase", "open", 1000);
    }

    function test_to_all_apps_the_start_page_wipes_32_px_to_the_left_while_the_pivot_stands() {
        openNow();
        changeHeld(1);
        for (const part of ["running", "pinned", "today", "recent", "searchField"])
            verifyLeaves(testCase.part(part), 0, -32, 0);
        compare(shiftOf(part("pivot")), Qt.point(0, 0));
        compare(part("pivot").opacity, 1);
        turner.elapsed = 149;
        verify(!named("apps").visible, "one after the other");
    }

    function test_to_all_apps_its_sections_come_from_the_right_from_front_to_back_once_the_start_page_has_gone_data() {
        return [
            { tag: "first", section: 0, at: 150 },
            { tag: "second", section: 1, at: 225 },
            { tag: "third", section: 2, at: 300 },
            { tag: "fourth", section: 3, at: 375 },
            { tag: "the fifth with the fourth", section: 4, at: 375 }
        ];
    }

    function test_to_all_apps_its_sections_come_from_the_right_from_front_to_back_once_the_start_page_has_gone(data) {
        start.width = 3000;
        openNow();
        changeHeld(1);
        turner.elapsed = 150;
        verify(named("apps").visible && !named("startPlace").visible);
        const sections = letterSections();
        verify(sections.length >= 5, `premise: ${sections.length} sections`);
        const section = sections[data.section];
        verifyAt(section, data.at, 32, 0, 0);
        const left = 1 - Landing.at(100 / 600, easeLanding);
        verifyAt(section, data.at + 100, 32 * left, 0, Landing.at(100 / 250, easeLanding));
        turner.elapsed = data.at + 599;
        verify(turner.turning.some(part => part.item === section));
        turner.elapsed = data.at + 600;
        verify(!turner.turning.some(part => part.item === section));
    }

    function test_back_to_start_the_apps_wipe_to_the_right_and_the_start_page_comes_from_the_left() {
        openNow();
        Prefs.motion = "off";
        named("pivot").select(1);
        Prefs.motion = "on";
        changeHeld(0);
        verifyLeaves(letterSections()[0], 0, 32, 0);
        turner.elapsed = 150;
        verifyAt(part("running"), 150, -32, 0, 0);
        verifyAt(part("pinned"), 225, -32, 0, 0);
        verifyAt(part("pinned"), 325, -32 * (1 - Landing.at(100 / 600, easeLanding)), 0, Landing.at(100 / 250, easeLanding));
    }

    function test_mirrored_the_start_page_wipes_to_the_right_and_the_apps_come_from_the_left() {
        start.LayoutMirroring.enabled = true;
        openNow();
        changeHeld(1);
        verifyLeaves(part("pinned"), 0, 32, 0);
        turner.elapsed = 150;
        verifyAt(letterSections()[0], 150, -32, 0, 0);
    }

    function test_a_change_of_place_called_back_brings_the_page_back_from_where_it_shows() {
        openNow();
        changeHeld(1);
        turner.elapsed = 75;
        const pinned = part("pinned");
        const stood = [shiftOf(pinned).x, pinned.opacity];
        verify(stood[0] < -1 && stood[1] < 1, `premise: ${stood}`);
        changeHeld(0);
        turner.elapsed = 0;
        compare([shiftOf(pinned).x, pinned.opacity], stood);
        turner.elapsed = 30;
        verify(shiftOf(pinned).x > stood[0] && pinned.opacity > stood[1]);
        verify(!named("apps").visible);
    }

    function test_closed_amid_a_change_of_place_the_page_that_had_not_come_does_not_flash() {
        openNow();
        changeHeld(1);
        turner.elapsed = 75;
        start.close(null);
        turner.paused = true;
        for (const time of [0, 50, 100]) {
            turner.elapsed = time;
            verify(!named("apps").visible, `at ${time} ms`);
        }
    }

    function test_escape_amid_a_change_the_page_that_shows_goes_from_where_it_stands() {
        openNow();
        changeHeld(1);
        turner.elapsed = 60;
        const pinned = part("pinned");
        const stood = [shiftOf(pinned).x, pinned.opacity];
        verify(stood[0] < -1 && stood[1] > 0.2 && stood[1] < 0.9, `premise: ${stood}`);
        start.close(null);
        turner.paused = true;
        turner.elapsed = 0;
        verify(named("startPlace").visible, "it has not vanished");
        compare([shiftOf(pinned).x, pinned.opacity], stood);
        turner.elapsed = 40;
        verify(pinned.opacity < stood[1] && shiftOf(pinned).y > 0);
        fuzzyCompare(shiftOf(pinned).x, stood[0], 0.001, "sideways it stays");
    }

    function test_called_back_after_escape_amid_a_change_the_page_that_shows_comes_back_and_the_pivot_names_it() {
        openNow();
        changeHeld(1);
        turner.elapsed = 40;
        start.close(null);
        turner.paused = true;
        turner.elapsed = 20;
        const pinned = part("pinned");
        const stood = [shiftOf(pinned).x, shiftOf(pinned).y, pinned.opacity];
        start.toggle();
        turner.paused = true;
        turner.elapsed = 0;
        compare([shiftOf(pinned).x, shiftOf(pinned).y, pinned.opacity], stood);
        compare(named("pivot").currentIndex, 0);
        verify(named("startPlace").visible && !named("apps").visible);
        turner.paused = false;
        tryCompare(start, "phase", "open", 3000);
        verify(named("startPlace").visible && !named("apps").visible);
        compare([shiftOf(pinned), pinned.opacity], [Qt.point(0, 0), 1]);
    }

    function test_called_back_after_a_press_neither_the_pressed_tile_nor_its_neighbour_jumps() {
        openNow();
        const pressed = pinnedTiles()[2];
        const beside = pinnedTiles()[0];
        pressed.activated();
        turner.paused = true;
        turner.elapsed = 75;
        const seen = tile => part("pinned").opacity * tile.opacity;
        const stood = [seen(pressed), seen(beside)];
        verify(stood[0] > 0.9 && stood[1] < 0.8, `premise: ${stood}`);
        start.toggle();
        turner.paused = true;
        turner.elapsed = 0;
        fuzzyCompare(seen(pressed), stood[0], 0.001);
        fuzzyCompare(seen(beside), stood[1], 0.001);
        start.close(null);
        turner.paused = true;
        turner.elapsed = 0;
        fuzzyCompare(seen(pressed), stood[0], 0.001, "nor sent away again");
        fuzzyCompare(seen(beside), stood[1], 0.001);
        start.toggle();
        tryCompare(start, "phase", "open", 3000);
        compare([seen(pressed), seen(beside)], [1, 1]);
    }

    function test_the_changes_of_place_run_in_real_frames_in_their_own_time() {
        openNow();
        for (const index of [1, 0]) {
            const started = Date.now();
            named("pivot").select(index);
            tryVerify(() => !turner.running, 5000);
            const took = Date.now() - started;
            verify(took >= 975 - 50 && took <= 975 + 300, `${took} ms for 150 + 225 + 600`);
        }
    }

    function test_a_finger_takes_every_part_through_its_wave_over_the_whole_way_and_back() {
        const way = start.screenHeight / 2;
        start.followFinger(1);
        compare(start.openingTime, 825);
        const parts = [["pivot", 0], ["running", 0], ["pinned", 75], ["today", 150], ["searchField", 150], ["recent", 225]];
        for (const share of [0, 0.2, 0.5, 1, 0.5, 0]) {
            start.followFinger(way * share);
            for (const [name, at] of parts) {
                const time = share * 825 - at;
                const left = 1 - Landing.at(Math.min(1, Math.max(0, time / 600)), easeLanding);
                verifyAt(part(name), share * 825, 0, 32 * left, Landing.at(Math.min(1, Math.max(0, time / 250)), easeLanding));
            }
        }
    }

    function test_the_window_that_takes_the_keyboard_back_leaves_its_tile_where_it_is_until_the_start_has_closed() {
        openNow();
        const order = () => start.runningTiles().map(tile => tile.uuid);
        compare(order(), ["notes", "mail"]);
        start.close(null);
        start.windows = [fakeWindow("notes", 2), fakeWindow("mail", 3)];
        compare(order(), ["notes", "mail"]);
        tryCompare(start, "phase", "closed", 1000);
        compare(order(), ["mail", "notes"]);
    }

    function test_a_start_without_a_size_waits_for_it_and_then_rises() {
        start.width = 0;
        start.open();
        verify(!turner.running);
        start.width = 2200;
        verify(turner.running);
        turner.paused = true;
        verifyArrives(part("pinned"), 75, 0, 32);
    }

    function test_under_reduced_motion_the_start_stands_open_at_once_changes_its_place_at_once_and_closes_at_once() {
        Prefs.motion = "off";
        start.open();
        compare(start.phase, "open");
        verifyResting();
        named("pivot").select(1);
        verify(!turner.running && named("apps").visible);
        named("pivot").select(0);
        verify(!turner.running && named("startPlace").visible);
        verifyResting();
        start.close(null);
        compare(start.phase, "closed");
    }

    function verifyResting() {
        verify(!turner.running);
        for (const name of ["pivot", "searchField", "running", "pinned", "today", "recent"]) {
            compare(shiftOf(part(name)), Qt.point(0, 0), name);
            compare(part(name).opacity, 1, name);
        }
    }
}
