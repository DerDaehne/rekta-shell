pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "Glide.js" as Glide

// The one answer to a press and the one tint, held against every part that has them.
TestCase {
    id: testCase

    name: "Press"
    visible: true
    when: windowShown
    width: 800
    height: 800

    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })

    Component {
        id: partsComponent

        Column {
            id: parts

            // The parts that acted, in order.
            property var acted: []

            width: 400

            Button { objectName: "button"; variant: "primary"; text: "speichern"; onClicked: parts.acted.push(objectName) }
            IconButton { objectName: "icon button"; icon: "close"; label: "schließen"; onClicked: parts.acted.push(objectName) }
            LiveMore { objectName: "updates waiting"; count: 2; onClicked: parts.acted.push(objectName) }
            AppBarButton { objectName: "bar word"; icon: "bell"; text: "meldungen und alles, was in der leiste steht"; onClicked: parts.acted.push(objectName) }
            MenuItem { objectName: "menu row"; text: "umbenennen" }
            MenuItem {
                objectName: "row with a control"
                text: "kopfhörer"

                Button { objectName: "trailing"; text: "mehr" }
            }
            ToggleButton { objectName: "toggle button"; width: parent.width; icon: "theme"; text: "dunkel"; checked: true }
            Tile { objectName: "tile"; opens: true }
            Combobox { objectName: "combobox"; width: parent.width; label: "app"; options: [{ value: "a", text: "a" }] }
            LongList { objectName: "list"; width: parent.width; height: 2 * Tokens.controlHeight; rows: [{ text: "eins", icon: "" }] }
        }
    }

    property var parts

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "on";
        parts = createTemporaryObject(partsComponent, testCase);
        waitForRendering(parts);
        mouseMove(testCase, testCase.width - 1, testCase.height - 1);
    }

    function cleanup() {
        Prefs.motion = "system";
    }

    function part(name) {
        return findChild(parts, name);
    }

    // What of the part sinks.
    function face(name) {
        return findChild(part(name), "box") ?? findChild(part(name), "face") ?? part(name);
    }

    function sinkingParts() {
        return ["button", "icon button", "updates waiting", "bar word", "menu row"].map(name => ({ tag: name }));
    }

    function test_a_press_sinks_it_over_duration_press_and_it_comes_back_over_duration_short_data() {
        return sinkingParts();
    }

    function test_a_press_sinks_it_over_duration_press_and_it_comes_back_over_duration_short(data) {
        const sinking = face(data.tag);
        compare(sinking.scale, 1, "at rest it stands whole");
        verify(!sinking.layer.enabled, "without a layer, so its words stay sharp");
        const ticks = Glide.ticks(testCase);
        const steps = Glide.record(sinking, "scale");
        const pressed = Date.now();
        mousePress(sinking);
        tryVerify(() => sinking.scale === Tokens.rowPressScale, 5000, "it has sunk");
        const down = steps.splice(0);
        const released = Date.now();
        mouseRelease(sinking);
        tryVerify(() => sinking.scale === 1, 5000, "it is back");
        const inStray = Glide.strayOf([{ steps: down, from: 1, to: Tokens.rowPressScale }], Tokens.durationPress, easeBase, pressed, ticks);
        verify(inStray < 0.08, `in over duration-press, off by ${inStray}`);
        const backStray = Glide.strayOf([{ steps, from: Tokens.rowPressScale, to: 1 }], Tokens.durationShort, easeBase, released, ticks);
        verify(backStray < 0.08, `back over duration-short, off by ${backStray}`);
    }

    // Presses until the pointer lets go while the part is on its way down, however late frames come.
    function letGoOnTheWay(sinking: Item): real {
        for (let tries = 0; tries < 20; tries++) {
            mousePress(sinking);
            tryVerify(() => sinking.scale < 1, 5000);
            const stood = sinking.scale;
            if (stood > Tokens.rowPressScale)
                return stood;
            mouseRelease(sinking);
            tryVerify(() => sinking.scale === 1, 5000);
        }
        fail("no frame showed it on its way down");
        return 1;
    }

    function test_a_click_shorter_than_the_sink_comes_back_from_where_it_stands_data() {
        return sinkingParts();
    }

    function test_a_click_shorter_than_the_sink_comes_back_from_where_it_stands(data) {
        const sinking = face(data.tag);
        const ticks = Glide.ticks(testCase);
        const stood = letGoOnTheWay(sinking);
        const steps = Glide.record(sinking, "scale");
        const released = Date.now();
        mouseRelease(sinking);
        tryVerify(() => sinking.scale === 1, 5000, "it is back");
        verify(steps.every(step => step.value >= stood), `it sinks no further than ${stood}`);
        // The share of the way that is left, duration-press at least (motion.md, "Turning round").
        const left = Math.floor(Math.max(100, 250 * (1 - stood) / 0.01));
        const stray = Glide.strayOf([{ steps, from: stood, to: 1 }], left, easeBase, released, ticks);
        verify(stray < 0.15, `over ${left} ms, off by ${stray}`);
    }

    function test_a_finger_s_tap_shows_the_whole_sink_however_short_data() {
        return sinkingParts();
    }

    function test_a_finger_s_tap_shows_the_whole_sink_however_short(data) {
        const sinking = face(data.tag);
        const steps = Glide.record(sinking, "scale");
        touchEvent(sinking).press(0, sinking).commit();
        touchEvent(sinking).release(0, sinking).commit();
        tryVerify(() => steps.length > 0 && sinking.scale === 1, 5000, "it sank and is back");
        fuzzyCompare(Math.min(...steps.map(step => step.value)), Tokens.rowPressScale, 0.0005);
        verify(!findChild(part(data.tag), "answer").held);
    }

    function test_a_finger_that_scrolls_away_lets_it_go_at_once_data() {
        return sinkingParts();
    }

    function test_a_finger_that_scrolls_away_lets_it_go_at_once(data) {
        const answer = findChild(part(data.tag), "answer");
        const sinking = face(data.tag);
        const touch = touchEvent(sinking);
        touch.press(0, sinking, 5, 5).commit();
        verify(answer.held);
        for (let way = 10; way <= 60; way += 10)
            touch.move(0, sinking, 5, 5 + way).commit();
        verify(!answer.held);
        touch.release(0, sinking, 5, 65).commit();
        compare(parts.acted, []);
    }

    function test_a_key_shows_the_whole_sink_data() {
        return sinkingParts();
    }

    function test_a_key_shows_the_whole_sink(data) {
        const steps = Glide.record(face(data.tag), "scale");
        part(data.tag).forceActiveFocus();
        keyClick(Qt.Key_Space);
        tryVerify(() => steps.length > 0 && face(data.tag).scale === 1, 5000);
        fuzzyCompare(Math.min(...steps.map(step => step.value)), Tokens.rowPressScale, 0.0005);
    }

    function test_a_click_at_the_very_edge_still_acts_once_it_has_sunk_away_from_the_pointer_data() {
        return sinkingParts().filter(row => row.tag !== "menu row");
    }

    function test_a_click_at_the_very_edge_still_acts_once_it_has_sunk_away_from_the_pointer(data) {
        Prefs.motion = "off";
        const at = face(data.tag).mapToItem(testCase, 0.1, face(data.tag).height / 2);
        mousePress(testCase, at.x, at.y);
        compare(face(data.tag).scale, Tokens.rowPressScale, "at once under reduced motion");
        verify(face(data.tag).mapFromItem(testCase, at.x, at.y).x < 0, "it left the pointer");
        compare(parts.acted, [], "it acts on release");
        mouseRelease(testCase, at.x, at.y);
        compare(parts.acted, [data.tag]);
        compare(face(data.tag).scale, 1);
    }

    function test_the_row_of_a_list_keeps_its_place_for_the_pointer_while_its_face_sinks() {
        Prefs.motion = "off";
        const row = part("menu row");
        mousePress(row, 0.1, row.height / 2);
        compare(face("menu row").scale, Tokens.rowPressScale);
        compare(row.scale, 1);
        const at = row.mapToItem(parts, 0.1, row.height / 2);
        compare(parts.childAt(at.x, at.y), row);
        mouseRelease(row, 0.1, row.height / 2);
    }

    function test_a_press_on_a_control_at_a_row_s_end_sinks_the_control_alone() {
        Prefs.motion = "off";
        mousePress(findChild(part("trailing"), "box"));
        compare(findChild(part("trailing"), "box").scale, Tokens.rowPressScale);
        compare(findChild(part("row with a control"), "face").scale, 1);
        mouseRelease(findChild(part("trailing"), "box"));
    }

    function test_what_cannot_act_does_not_sink_data() {
        return [{ tag: "button" }, { tag: "icon button" }, { tag: "bar word" }, { tag: "menu row" }];
    }

    function test_what_cannot_act_does_not_sink(data) {
        Prefs.motion = "off";
        part(data.tag).disabledReason = "funk gesperrt";
        mousePress(face(data.tag));
        compare(face(data.tag).scale, 1);
        mouseRelease(face(data.tag));
    }

    function tintedParts() {
        return [
            { tag: "button", tint: "press" },
            { tag: "icon button", tint: "press" },
            { tag: "updates waiting", tint: "tint" },
            { tag: "bar word", tint: "press" },
            { tag: "menu row", tint: "tint" },
            { tag: "toggle button", tint: "press" },
            { tag: "tile", tint: "tint" },
            { tag: "combobox", tint: "buttonTint" },
            { tag: "list", tint: "tint" }
        ];
    }

    function test_its_tint_fades_both_ways_over_duration_short_whatever_it_lies_on_data() {
        return tintedParts();
    }

    function test_its_tint_fades_both_ways_over_duration_short_whatever_it_lies_on(data) {
        const tint = findChild(part(data.tag), data.tint);
        compare(tint.color, Tokens.color.hover);
        compare(tint.opacity, 0);
        const ticks = Glide.ticks(testCase);
        const steps = Glide.record(tint, "opacity");
        for (const [from, to, act] of [[0, 1, () => mouseMove(tint)], [1, 0, () => mouseMove(testCase, testCase.width - 1, testCase.height - 1)]]) {
            const since = Date.now();
            act();
            tryVerify(() => tint.opacity === to, 5000);
            const stray = Glide.strayOf([{ steps: steps.splice(0), from, to }], Tokens.durationShort, easeBase, since, ticks);
            verify(stray < 0.08, `from ${from} to ${to}, off by ${stray}`);
        }
    }

    function test_a_tint_turned_round_on_its_way_goes_back_from_where_it_stands() {
        const tint = findChild(part("menu row"), "tint");
        const ticks = Glide.ticks(testCase);
        mouseMove(tint);
        tryVerify(() => tint.opacity > 0, 5000);
        const stood = tint.opacity;
        const steps = Glide.record(tint, "opacity");
        const since = Date.now();
        mouseMove(testCase, testCase.width - 1, testCase.height - 1);
        tryVerify(() => tint.opacity === 0, 5000);
        const stray = Glide.strayOf([{ steps, from: stood, to: 0 }], Math.floor(Math.max(100, 250 * stood)), easeBase, since, ticks);
        verify(stray < 0.15, `off by ${stray}`);
    }

    function test_what_cannot_act_does_not_answer_a_key_data() {
        return [{ tag: "button" }, { tag: "icon button" }, { tag: "bar word" }, { tag: "menu row" }];
    }

    function test_what_cannot_act_does_not_answer_a_key(data) {
        part(data.tag).forceActiveFocus();
        keyPress(Qt.Key_Space);
        verify(findChild(part(data.tag), "answer").held, "able to act it answers");
        keyRelease(Qt.Key_Space);
        tryVerify(() => face(data.tag).scale === 1 && !findChild(part(data.tag), "answer").held, 5000);
        part(data.tag).disabledReason = "funk gesperrt";
        keyPress(Qt.Key_Space);
        verify(!findChild(part(data.tag), "answer").held);
        keyRelease(Qt.Key_Space);
    }

    function test_a_pending_button_does_not_answer_a_key() {
        part("button").pending = true;
        part("button").forceActiveFocus();
        keyPress(Qt.Key_Space);
        verify(!findChild(part("button"), "answer").held);
        keyRelease(Qt.Key_Space);
        compare(parts.acted, []);
    }

    Component {
        id: neighboursComponent

        Column {
            Button { objectName: "button"; text: "ein knopf, dessen worte viel platz brauchen"; onClicked: testCase.parts.acted.push("button") }
            Button { objectName: "below button"; text: "ein knopf, dessen worte viel platz brauchen"; onClicked: testCase.parts.acted.push("below") }
            AppBarButton { objectName: "bar word"; text: "meldungen und alles, was in der leiste steht"; onClicked: testCase.parts.acted.push("bar word") }
            AppBarButton { objectName: "below bar word"; text: "meldungen und alles, was in der leiste steht"; onClicked: testCase.parts.acted.push("below") }
            LiveMore { objectName: "updates waiting"; width: 500; count: 2; onClicked: testCase.parts.acted.push("updates waiting") }
            LiveMore { objectName: "below updates waiting"; width: 500; count: 2; onClicked: testCase.parts.acted.push("below") }
        }
    }

    function test_a_part_on_its_way_back_takes_no_press_meant_for_its_neighbour_data() {
        return [{ tag: "button" }, { tag: "bar word" }, { tag: "updates waiting" }];
    }

    function test_a_part_on_its_way_back_takes_no_press_meant_for_its_neighbour(data) {
        parts.visible = false;
        const column = createTemporaryObject(neighboursComponent, testCase);
        waitForRendering(column);
        const first = findChild(column, data.tag);
        const sinking = findChild(first, "box") ?? first;
        const below = findChild(column, `below ${data.tag}`).mapToItem(testCase, 50, 1);
        mousePress(sinking);
        tryVerify(() => sinking.scale === Tokens.rowPressScale, 5000);
        mouseRelease(sinking);
        mousePress(testCase, below.x, below.y);
        mouseRelease(testCase, below.x, below.y);
        compare(parts.acted, [data.tag, "below"]);
    }

    function test_pressed_again_before_a_short_tap_has_sunk_whole_it_stays_down() {
        const sinking = face("button");
        const answer = findChild(part("button"), "answer");
        const finger = touchEvent(sinking);
        finger.press(0, sinking).commit();
        finger.release(0, sinking).commit();
        verify(answer.lettingGo, "the tap still sinks");
        finger.press(0, sinking).commit();
        tryVerify(() => sinking.scale === Tokens.rowPressScale, 5000);
        wait(50);
        verify(answer.held && sinking.scale === Tokens.rowPressScale, "held it stays down");
        finger.release(0, sinking).commit();
        tryVerify(() => sinking.scale === 1, 5000);
    }
}
