pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import Start
import "Landing.js" as Landing

// How the Start's parts move: they rise in reading order, the pivot ahead, on the way in from the windows; they turn out
// about Rekta's leading edge on the way out, and between its places. The Start here is 1600 × 900 with three pinned apps,
// no window.
TestCase {
    id: testCase

    name: "StartTurn"
    visible: true
    when: windowShown
    width: 1600
    height: 900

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

    Component {
        id: startComponent

        StartPlace {
            width: testCase.width
            height: testCase.height
            windows: []
            pinned: [testCase.fakeApp("systemsettings"), testCase.fakeApp("dolphin"), testCase.fakeApp("konsole")]
        }
    }

    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var start
    property var turner

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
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

    function openNow() {
        Prefs.motion = "off";
        start.open();
        Prefs.motion = "system";
        waitForRendering(start);
    }

    function verifyRising(turns: var) {
        verify(turns.length > 0);
        for (const turn of turns) {
            compare(turn.rises, true, turn.part.item.objectName);
            compare(rotationOf(turn.part.item), null, ` never turns`);
        }
    }

    function verifyTurningOutAboutTheLeadingEdge(turns: var) {
        verify(turns.length > 0);
        for (const turn of turns) {
            compare(turn.axis, Qt.vector3d(0, 1, 0), turn.part.item.objectName);
            fuzzyCompare(turn.duration, Geometry.startTempo * Tokens.durationShort * Turnstile.heft(turn.part.width, turn.part.height), 1e-9, turn.part.item.objectName);
        }
    }

    function rotationOf(item: Item): var {
        return Array.from(item.transform).find(transform => (transform as Rotation) !== null) ?? null;
    }

    function liftOf(item: Item): real {
        return (Array.from(item.transform).find(transform => (transform as Translate) !== null) as Translate)?.y ?? 0;
    }

    function turnOf(turns: var, item: Item): var {
        return turns.find(turn => turn.part.item === item);
    }

    function pinnedTiles(): var {
        return findChild(named("pinned"), "grid").children.filter(item => (item as Tile) !== null);
    }

    // The section heads in the order they stand, front to back.
    function headings(turns: var): var {
        return turns.filter(turn => turn.part.item.objectName === "heading").sort((a, b) => a.part.x - b.part.x).map(turn => turn.part.item);
    }

    // The Start opening, its parts planned and held where they wait to turn in.
    function holdTheOpening() {
        Prefs.motion = "on";
        start.open();
        tryVerify(() => turner.running, 2000);
        turner.paused = true;
    }

    function test_opening_the_pivot_rises_at_once_then_the_search_field_the_strip_and_the_rest_a_greet_step_apart_after_75_percent_of_the_pivot() {
        start.width = 1200;
        holdTheOpening();
        const turns = turner.arrivingTurns;
        verifyRising(turns);
        const startOf = item => turnOf(turns, item).at - turner.handOverAt;
        compare(startOf(named("pivot")), 0);
        compare(startOf(named("searchField")), 262.5, "a row of its own by its top, below the titles'");
        compare(startOf(named("sectionStrip")), 300);
        compare(headings(turns).map(startOf), [337.5, 337.5, 337.5], "four steps at most: the rest go with the fourth");
        compare(pinnedTiles().map(startOf), [337.5, 337.5, 337.5]);
    }

    function test_opening_no_part_starts_before_a_part_in_a_row_above_it() {
        holdTheOpening();
        const turns = turner.arrivingTurns;
        for (const lower of turns) {
            const overtaken = turns.find(upper => Turnstile.rowOf(upper.part) < Turnstile.rowOf(lower.part) && upper.at > lower.at);
            verify(!overtaken, overtaken ? `${lower.part.item} starts before ${overtaken.part.item}` : "");
        }
    }

    function test_opening_each_part_rises_32_px_over_300_ms_and_is_whole_after_125_whatever_its_size() {
        holdTheOpening();
        for (const turn of turner.arrivingTurns) {
            const name = turn.part.item.objectName;
            compare(turn.duration, 300, name);
            compare(turn.fade, 125, name);
            compare(liftOf(turn.part.item), Tokens.arriveDistance, name);
        }
    }

    function test_nothing_but_the_pivot_moves_until_262_5_ms_and_then_the_next_part_follows() {
        start.width = 1200;
        holdTheOpening();
        const others = turner.arrivingTurns.filter(turn => turn.part.item !== named("pivot"));
        for (let time = 0; time < 262.5; time += 1000 / 240) {
            turner.elapsed = turner.handOverAt + time;
            for (const turn of others)
                compare(liftOf(turn.part.item), Tokens.arriveDistance, `${turn.part.item.objectName} at ${time} ms`);
        }
        verify(liftOf(named("pivot")) < Tokens.arriveDistance, "the pivot has been rising");
        turner.elapsed = turner.handOverAt + 262.5 + 1000 / 240;
        verify(liftOf(named("searchField")) < Tokens.arriveDistance, "the search field has begun");
        compare(liftOf(named("sectionStrip")), Tokens.arriveDistance);
    }

    function test_opening_waits_79_ms_for_the_windows_and_shows_nothing_of_the_start_until_then() {
        Prefs.motion = "on";
        start.open();
        compare(named("waitForWindows").interval, 79);
        verify(named("waitForWindows").running);
        verify(!named("body").visible);
        tryVerify(() => turner.running, 2000);
        compare(turner.handOverAt, 0, "nothing to leave: the first part rises in the first frame");
    }

    // Two boxes {x, y, width, height} overlap by more than a rounding error.
    function overlap(a: var, b: var): bool {
        const apart = 0.5;
        return a.x + a.width > b.x + apart && b.x + b.width > a.x + apart && a.y + a.height > b.y + apart && b.y + b.height > a.y + apart;
    }

    // The box a part is drawn in, its lift included.
    function drawnBox(item: Item): var {
        const corners = [[0, 0], [item.width, 0], [0, item.height], [item.width, item.height]].map(([x, y]) => item.mapToItem(null, x, y));
        const xs = corners.map(corner => corner.x);
        const ys = corners.map(corner => corner.y);
        return {
            x: Math.min(...xs),
            y: Math.min(...ys),
            width: Math.max(...xs) - Math.min(...xs),
            height: Math.max(...ys) - Math.min(...ys)
        };
    }

    // Two parts cross when, in one frame of the opening, the boxes they are drawn in overlap though their boxes at rest
    // do not: a part rising through the one above it, or a later one over an earlier one.
    function test_opening_no_two_parts_ever_cross_in_any_frame() {
        holdTheOpening();
        const turns = turner.arrivingTurns;
        const end = Math.max(...turns.map(turn => turn.at + turn.duration));
        const apartAtRest = [];
        turns.forEach((a, index) => apartAtRest.push(...turns.slice(index + 1).filter(b => !overlap(a.part, b.part)).map(b => [a, b])));
        verify(apartAtRest.length > 40, `${apartAtRest.length} pairs`);
        for (let time = turner.handOverAt; time <= end; time += 1000 / 60) {
            turner.elapsed = time;
            const crossing = apartAtRest.find(([a, b]) => overlap(drawnBox(a.part.item), drawnBox(b.part.item)));
            verify(!crossing, crossing ? `${crossing[0].part.item} and ${crossing[1].part.item} at ${time - turner.handOverAt} ms` : "");
        }
    }

    function test_the_start_rests_716_5_ms_after_meta_79_for_the_windows_and_637_5_for_the_parts() {
        holdTheOpening();
        const end = Math.max(...turner.arrivingTurns.map(turn => turn.at + turn.duration - turner.handOverAt));
        compare(end, 637.5);
        compare(named("waitForWindows").interval + end, 716.5);
    }

    function test_closed_back_the_parts_turn_out_about_the_leading_edge() {
        openNow();
        keyClick(Qt.Key_Escape);
        verify(turner.back);
        verifyTurningOutAboutTheLeadingEdge(turner.leavingTurns);
        compare(turner.handOverAt, Turnstile.nextPlaceAt(turner.leavingTurns));
    }

    function test_after_a_tile_press_the_parts_turn_out_forward_and_the_pressed_tile_last() {
        openNow();
        const pressed = pinnedTiles()[1];
        mouseClick(pressed);
        verify(!turner.back);
        verifyTurningOutAboutTheLeadingEdge(turner.leavingTurns);
        compare(turner.leavingTurns[turner.leavingTurns.length - 1].part.item, pressed);
        verify(turner.leavingTurns.every(turn => turn.at <= turnOf(turner.leavingTurns, pressed).at));
    }

    // As the Start steps aside for an app started elsewhere.
    function test_left_forward_without_a_tile_the_parts_turn_out_about_the_leading_edge() {
        openNow();
        start.leave({
            back: false,
            pressed: null
        });
        verify(!turner.back);
        verifyTurningOutAboutTheLeadingEdge(turner.leavingTurns);
    }

    function test_a_finger_takes_every_part_s_rise_on_monotonically_and_back_the_same_way() {
        Prefs.motion = "on";
        const way = start.screenHeight / 2;
        const steps = 20;
        const lifts = [];
        for (let step = 0; step <= steps; step++) {
            start.followFinger(way * step / steps);
            lifts.push(turner.arrivingTurns.map(turn => liftOf(turn.part.item)));
        }
        verify(turner.arrivingTurns.length > 5, `${turner.arrivingTurns.length} parts`);
        compare(lifts[0].every(lift => lift === Tokens.arriveDistance), true, "all wait in their first pose");
        compare(lifts[steps].every(lift => lift === 0), true, "all at rest at the end of the way");
        for (let step = 1; step <= steps; step++)
            verify(lifts[step].every((lift, index) => lift <= lifts[step - 1][index]), `on at step ${step}`);
        for (let step = steps; step >= 0; step--) {
            start.followFinger(way * step / steps);
            compare(turner.arrivingTurns.map(turn => liftOf(turn.part.item)), lifts[step], `back at step ${step}`);
        }
        start.letFingerGo();
    }

    function test_a_press_on_a_tile_ends_the_rise_with_every_part_at_rest_data() {
        return [
            {
                tag: "before its part has started",
                time: 0
            },
            {
                tag: "in the middle of the rise",
                time: 320
            }
        ];
    }

    function test_a_press_on_a_tile_ends_the_rise_with_every_part_at_rest(data) {
        holdTheOpening();
        const items = turner.arrivingTurns.map(turn => turn.part.item);
        turner.elapsed = turner.handOverAt + data.time;
        waitForRendering(start);
        mouseClick(pinnedTiles()[2]);
        verify(turner.leavingTurns.length > 0, "turning out after the press");
        for (const item of items)
            compare(liftOf(item), 0, item.objectName);
    }

    // A finger takes the opening to `share` of its way: every part stands where its plan puts it at that moment.
    function test_a_finger_at_0_half_and_the_whole_way_leaves_every_part_on_its_plan() {
        Prefs.motion = "on";
        for (const share of [0, 0.5, 1]) {
            start.followFinger(start.screenHeight / 2 * share);
            const time = share * start.openingTime - named("waitForWindows").interval;
            for (const turn of turner.arrivingTurns) {
                const name = `${turn.part.item.objectName} at ${share}`;
                const liftAt = moment => Tokens.arriveDistance * (1 - Landing.at(Math.min(1, Math.max(0, (moment - turn.at) / turn.duration)), Tokens.easeLanding));
                const fadeAt = moment => Landing.at(Math.min(1, Math.max(0, (moment - turn.at) / turn.fade)), Tokens.easeLanding);
                const frame = 1000 / 240;
                const lift = liftOf(turn.part.item);
                const fade = turn.part.item.opacity;
                verify(lift <= liftAt(time - frame) + 1e-6 && lift >= liftAt(time + frame) - 1e-6, `${name}: lift ${lift}`);
                verify(fade >= fadeAt(time - frame) - 1e-6 && fade <= fadeAt(time + frame) + 1e-6, `${name}: fade ${fade}`);
            }
        }
        start.letFingerGo();
    }

    function test_a_change_of_place_inside_the_start_turns_about_rekta_s_leading_edge_and_rises_nowhere() {
        openNow();
        keyClick(Qt.Key_Right);
        verify(turner.running);
        for (const turn of turner.leavingTurns) {
            compare(turn.axis, Qt.vector3d(0, 1, 0));
            compare(turn.rises, undefined);
        }
    }

    // Sampled per frame: the change between start and "alle apps" is a change between two places called up (motion.md:147).
    function test_a_change_of_place_inside_the_start_turns_at_half_pace_in_real_frames() {
        openNow();
        keyClick(Qt.Key_Right);
        verifyTurningOutAboutTheLeadingEdge(turner.leavingTurns);
        const started = Date.now();
        tryVerify(() => !turner.running, 5000);
        const took = Date.now() - started;
        const plannedEnd = Math.max(...turner.arrivingTurns.map(turn => turn.at + turn.duration));
        verify(took >= plannedEnd - 50 && took <= plannedEnd + 150, `${took} ms for a plan of ${plannedEnd}`);
    }

    function test_a_change_of_place_back_to_start_turns_at_half_pace_in_real_frames() {
        openNow();
        keyClick(Qt.Key_Right);
        tryVerify(() => !turner.running, 5000);
        keyClick(Qt.Key_Left);
        verify(turner.back);
        verifyTurningOutAboutTheLeadingEdge(turner.leavingTurns);
        const started = Date.now();
        tryVerify(() => !turner.running, 5000);
        const took = Date.now() - started;
        const plannedEnd = Math.max(...turner.arrivingTurns.map(turn => turn.at + turn.duration));
        verify(took >= plannedEnd - 50 && took <= plannedEnd + 150, `${took} ms for a plan of ${plannedEnd}`);
    }

    function test_under_reduced_motion_the_start_stands_open_at_once_and_closes_at_once() {
        Prefs.motion = "off";
        compare(named("waitForWindows").interval, 0);
        start.open();
        verify(!turner.running);
        compare(start.phase, "open");
        for (const tile of pinnedTiles()) {
            compare(liftOf(tile), 0);
            compare(tile.opacity, 1);
        }
        keyClick(Qt.Key_Escape);
        verify(!turner.running);
        tryCompare(start, "phase", "closed", 1000);
    }
}
