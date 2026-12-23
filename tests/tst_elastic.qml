pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "../shell/Rekta/Reveal.js" as Reveal

// What answers while someone scrolls: the gaps between items and the end of a scroller.
TestCase {
    id: testCase

    name: "Elastic"
    visible: true
    when: windowShown
    width: 600
    height: 500

    component Row: Rectangle {
        readonly property bool turnsWhole: true

        width: 200
        color: Tokens.color.surface
    }

    // Rows of unequal height, a heading between them, in a list and beside it.
    Component {
        id: listComponent

        Scroller {
            id: list

            width: 200
            height: 400
            contentWidth: width
            contentHeight: column.height

            ThinScrollbar {
                view: list
            }

            Column {
                id: column

                objectName: "column"
                spacing: 7

                Repeater {
                    model: 60

                    Row {
                        required property int index

                        objectName: `row${index}`
                        height: 23 + index % 5 * 31

                        MouseArea {
                            anchors.fill: parent
                            onPressed: testCase.pressed = parent.index
                        }
                    }
                }
            }
        }
    }

    property var view

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "on";
        view = createTemporaryObject(listComponent, testCase);
        waitForRendering(view);
        compare(Tokens.durationShort > 0, true);
    }

    function cleanup() {
        Prefs.motion = "system";
    }

    property int pressed: -1

    function row(index: int): var {
        return findChild(view, `row${index}`);
    }

    function shiftOf(item: Item): real {
        const shift = Array.from(item.transform).find(transform => transform instanceof Translate);
        return shift ? shift.y + shift.x : 0;
    }

    function rows(): var {
        return Array.from(findChild(view, "column").children).filter(item => item.height > 0);
    }

    // The rows in sight of `view` as they stand, from the top: where they lie at rest and how far each is shifted.
    function inSight(): var {
        const top = view.contentY, bottom = top + view.height;
        return rows().filter(item => item.y + item.height > top && item.y < bottom).map(item => ({
                    middle: item.y + item.height / 2 - top - view.height / 2,
                    shift: shiftOf(item)
                }));
    }

    // Scrolls on by `speed` px a ms for `time` ms, `dt` ms a frame, without the event loop.
    function scrollSteadily(speed: real, time: real, dt: real) {
        for (let at = 0; at < time; at += dt) {
            view.contentY += speed * dt;
            view.elastic.answer(speed * dt, speed * dt);
            view.elastic.step(dt);
        }
    }

    function growths(shifts: var): var {
        return shifts.slice(1).map((item, k) => item.shift - shifts[k].shift);
    }

    function test_the_gaps_grow_with_the_speed_up_to_10_px_at_1_8_px_a_ms_data() {
        return [
            { tag: "half the speed", speed: 0.9, gap: 5 },
            { tag: "full", speed: 1.8, gap: 10 },
            { tag: "faster", speed: 5, gap: 10 }
        ];
    }

    // The tallest neighbours, two rows of 147 px and 116 px, lie farthest apart; all others' gaps grow by less.
    function test_the_gaps_grow_with_the_speed_up_to_10_px_at_1_8_px_a_ms(data) {
        view.contentY = 500;
        scrollSteadily(data.speed, 600, 4);
        const pitch = 147 + 7;
        for (const item of inSight())
            fuzzyCompare(item.shift, item.middle / pitch * data.gap, 0.05, `${item.middle} from the middle`);
        const grown = growths(inSight());
        verify(grown.every(growth => growth > 0 && growth <= data.gap), `${grown}`);
    }

    function test_the_gap_follows_the_speed_with_70_ms_and_the_length_of_a_frame_does_not_matter() {
        const shifts = [70, 10, 4].map(dt => {
            view.elastic.rest();
            view.contentY = 500;
            scrollSteadily(1.8, 70, dt);
            const [first] = inSight();
            return first.shift / first.middle;
        });
        fuzzyCompare(shifts[0], 10 * (1 - Math.exp(-1)) / 154, 1e-4);
        fuzzyCompare(shifts[1], shifts[0], 1e-4);
    }

    function test_a_wheel_turned_fast_moves_the_rows_apart_from_the_middle_in_every_frame_and_none_overlap() {
        view.contentY = 1000;
        const frames = [];
        const watch = () => frames.push(inSight());
        testCase.Window.window.afterAnimating.connect(watch);
        for (let i = 0; i < 10; i++) {
            mouseWheel(view, 100, 200, 0, -120);
            wait(16);
        }
        tryVerify(() => !view.elastic.running);
        testCase.Window.window.afterAnimating.disconnect(watch);
        const moved = frames.filter(shifts => shifts.some(item => item.shift !== 0));
        verify(moved.length > 5, `${moved.length} frames`);
        for (const shifts of moved) {
            verify(growths(shifts).every(growth => growth > -1e-6 && growth <= Tokens.scrollGap), `${growths(shifts)}`);
            // A flick may take the view on by up to 50 px once the frame's shifts are laid.
            verify(shifts.filter(item => Math.abs(item.middle) > 50).every(item => item.shift * item.middle >= 0), "away from the middle");
        }
    }

    // The rows that come into sight in a frame are shifted in that frame, however far the view went in it.
    function test_a_second_fast_flick_moves_the_rows_that_come_into_sight_too_and_none_overlaps() {
        view.contentY = 500;
        const frames = [];
        const watch = () => frames.push({ at: view.contentY, shifts: inSight() });
        testCase.Window.window.afterAnimating.connect(watch);
        // The second flick starts after the frames of the first, as each step of a wheel does.
        view.flick(0, -2000);
        wait(50);
        view.cancelFlick();
        wait(1);
        view.flick(0, -6000);
        tryVerify(() => !view.elastic.running && !view.moving);
        testCase.Window.window.afterAnimating.disconnect(watch);
        const farthest = Math.max(...frames.slice(1).map((frame, k) => frame.at - frames[k].at));
        verify(farthest > 2 * Tokens.scrollGive, `${farthest} px in one frame`);
        for (const frame of frames)
            verify(growths(frame.shifts).every(growth => growth > -1e-6 && growth <= Tokens.scrollGap), `${growths(frame.shifts)}`);
    }

    function test_the_position_and_the_layout_are_those_of_a_scroll_without_an_answer() {
        const before = rows().map(item => item.y);
        const height = view.contentHeight;
        view.contentY = 1000;
        view.elastic.answer(200, 200);
        view.elastic.step(20);
        verify(shiftOf(inSightItem()) !== 0);
        compare(view.contentY, 1000);
        compare(view.contentHeight, height);
        compare(rows().map(item => item.y), before);
    }

    function inSightItem(): var {
        return rows().find(item => item.y > view.contentY + 250);
    }

    function test_only_rows_near_the_view_take_a_shift() {
        view.contentY = 2000;
        scrollSteadily(1.8, 100, 4);
        for (const item of rows()) {
            const far = Math.abs(item.y + item.height / 2 - view.contentY - 200) - item.height / 2;
            if (far > 400)
                compare(item.transform.length, 0, item.objectName);
            else if (far < 200)
                compare(item.transform.length, 1, item.objectName);
        }
    }

    function test_at_rest_nothing_is_moved_and_nothing_runs() {
        view.contentY = 1000;
        mouseWheel(view, 100, 200, 0, -120);
        tryVerify(() => view.elastic.running);
        tryVerify(() => !view.elastic.running);
        verify(rows().every(item => item.transform.length === 0));
        compare(view.elastic.resources.filter(object => object instanceof Translate).length, 0);
    }

    function test_the_end_gives_up_to_16_px_less_for_every_further_bit_and_comes_back_without_overshoot_data() {
        return [
            { tag: "at the bottom", forward: 1 },
            { tag: "at the top", forward: -1 }
        ];
    }

    function test_the_end_gives_up_to_16_px_less_for_every_further_bit_and_comes_back_without_overshoot(data) {
        const bottom = view.contentHeight - view.height;
        view.contentY = data.forward > 0 ? bottom : 0;
        const last = row(data.forward > 0 ? 59 : 0);
        const given = [100, 200, 5000].map(px => {
            view.elastic.rest();
            view.elastic.answer(0, data.forward * px);
            view.elastic.step(70);
            return -data.forward * shiftOf(last);
        });
        fuzzyCompare(given[0], 16 * (1 - Math.exp(-100 / 70)) * (1 - Math.exp(-1)), 0.01);
        verify(given[1] > given[0] && given[1] - given[0] < given[0], `${given}`);
        verify(given[2] < 16);
        let before = 0, back = false;
        for (let i = 0; i < 100 && view.elastic.running; i++) {
            view.elastic.step(8);
            const shift = -data.forward * shiftOf(last);
            verify(shift >= 0 && shift <= 16, "never past where it rests");
            back = back || shift < before;
            verify(!back || shift <= before, "once back, on back");
            before = shift;
        }
        verify(!view.elastic.running);
    }

    function test_the_wheel_turned_on_at_the_end_gives_and_turned_back_from_it_does_not() {
        view.contentY = view.contentHeight - view.height;
        mouseWheel(view, 100, 200, 0, -120);
        tryVerify(() => shiftOf(row(59)) < -1);
        compare(view.contentY, view.contentHeight - view.height);
        tryVerify(() => !view.elastic.running);
        view.elastic.answer(0, -100);
        verify(!view.elastic.running, "there is room that way");
    }

    function test_a_finger_that_pulls_on_at_the_end_makes_it_give() {
        view.contentY = view.contentHeight - view.height;
        const finger = touchEvent(view);
        finger.press(0, view, 100, 300).commit();
        for (let y = 290; y > 100; y -= 10) {
            finger.move(0, view, 100, y).commit();
            wait(5);
        }
        verify(shiftOf(row(59)) < -1, `${shiftOf(row(59))}`);
        compare(view.contentY, view.contentHeight - view.height);
        finger.release(0, view, 100, 100).commit();
        tryVerify(() => !view.elastic.running);
    }

    function test_a_finger_that_scrolls_moves_the_rows_apart() {
        view.contentY = 1000;
        const finger = touchEvent(view);
        finger.press(0, view, 100, 350).commit();
        for (let y = 330; y > 30; y -= 20) {
            finger.move(0, view, 100, y).commit();
            wait(5);
        }
        verify(growths(inSight()).some(growth => growth > 0.5));
        finger.release(0, view, 100, 30).commit();
    }

    function test_a_jump_a_restored_position_and_a_glide_say_nothing() {
        view.contentY = 1500;
        verify(!view.elastic.running);
        const glide = createTemporaryObject(glideComponent, testCase, { target: view });
        glide.start();
        tryVerify(() => view.contentY > 1600);
        verify(!view.elastic.running);
        tryVerify(() => !glide.running);
        verify(!view.elastic.running);
    }

    Component {
        id: glideComponent

        NumberAnimation {
            property: "contentY"
            to: 2000
            duration: 200
        }
    }

    function test_a_focus_brought_into_view_lands_where_it_lies_and_the_rows_are_at_rest() {
        scrollSteadily(1.8, 200, 4);
        const target = row(12);
        Reveal.intoView(target, target.height, 6);
        verify(!view.elastic.running);
        compare(view.contentY + view.height, target.y + target.height + 6);
        verify(rows().every(item => item.transform.length === 0));
    }

    function test_under_reduced_motion_nothing_answers() {
        Prefs.motion = "off";
        view.contentY = 1000;
        mouseWheel(view, 100, 200, 0, -120);
        wait(0);
        view.elastic.answer(200, 200);
        verify(!view.elastic.running);
    }

    function test_a_list_that_fits_does_not_give() {
        view.height = view.contentHeight + 10;
        view.elastic.answer(0, 100);
        verify(!view.elastic.running);
    }

    function test_rows_that_go_or_come_during_a_scroll_leave_the_others_apart() {
        view.contentY = 1000;
        scrollSteadily(1.8, 100, 4);
        const repeater = Array.from(findChild(view, "column").children).find(item => item instanceof Repeater);
        for (const count of [40, 60]) {
            repeater.model = count;
            scrollSteadily(1.8, 40, 4);
            findChild(view, "column").forceLayout();
        }
        scrollSteadily(1.8, 100, 4);
        verify(growths(inSight()).every(growth => growth > 0));
        view.elastic.rest();
        verify(rows().every(item => item.transform.length === 0));
    }

    function test_a_press_lands_on_the_row_where_it_shows() {
        view.contentY = 1000;
        scrollSteadily(1.8, 600, 4);
        const item = rows().find(at => at.y > view.contentY && shiftOf(at) < -3);
        const picture = item.y - view.contentY + shiftOf(item);
        testCase.pressed = -1;
        mouseClick(view, 100, picture + 1);
        compare(testCase.pressed, item.index);
    }

    // Rows that take a tap only where it began, as the notifications and a menu's items do.
    Component {
        id: tapsComponent

        Scroller {
            width: 200
            height: 400
            contentHeight: taps.height

            Column {
                id: taps

                objectName: "column"

                Repeater {
                    model: 60

                    Row {
                        id: tapped

                        required property int index

                        objectName: `row${index}`
                        height: 50

                        TapHandler {
                            onTapped: testCase.pressed = tapped.index
                        }
                        DragHandler {
                            target: null
                            yAxis.enabled: false
                        }
                    }
                }
            }
        }
    }

    // The place just inside the leading edge of a row that is about to settle downwards, away from under it.
    function makeSettlingTaps(): var {
        view = createTemporaryObject(tapsComponent, testCase);
        waitForRendering(view);
        view.contentY = 1000;
        scrollSteadily(1.8, 600, 4);
        testCase.pressed = -1;
        const item = rows().find(at => at.y - view.contentY + shiftOf(at) > 0 && shiftOf(at) < -5);
        return { row: item, y: item.y - view.contentY + shiftOf(item) + 2 };
    }

    function test_a_click_held_while_the_rows_were_settling_counts_and_they_settle_after_it_data() {
        return [
            { tag: "short", time: 60 },
            { tag: "long", time: 500 }
        ];
    }

    function test_a_click_held_while_the_rows_were_settling_counts_and_they_settle_after_it(data) {
        const at = makeSettlingTaps();
        mousePress(view, 100, at.y);
        const held = shiftOf(at.row);
        wait(data.time);
        compare(shiftOf(at.row), held);
        mouseRelease(view, 100, at.y);
        compare(testCase.pressed, at.row.index);
        waitForRendering(view);
        verify(shiftOf(at.row) < held / 2, "from where it stood, not at once");
        tryVerify(() => !view.elastic.running);
    }

    Component {
        id: menuComponent

        Menu {
            property string chosenText

            area: Qt.size(400, 300)
            onChosen: item => chosenText = item.text

            Repeater {
                model: 30

                delegate: MenuItem {
                    required property int index

                    text: `run ${index}`
                }
            }
        }
    }

    // A menu and a combobox hold the press themselves and look for the row as it is let go.
    function test_a_click_on_a_settling_menu_chooses_the_item_it_was_pressed_on() {
        const menu = createTemporaryObject(menuComponent, testCase);
        menu.openAt(0);
        tryCompare(menu, "entry", 1);
        const list = findChild(menu, "scroller");
        list.contentY = 200;
        for (let i = 0; i < 100; i++) {
            list.elastic.answer(8, 8);
            list.elastic.step(4);
        }
        const item = menu.items().find(at => at.mapToItem(list, 0, 0).y > 0 && shiftOf(at) < -5);
        const y = item.mapToItem(list, 0, 0).y + 2;
        mousePress(list, 60, y);
        wait(150);
        mouseRelease(list, 60, y);
        compare(menu.chosenText, item.text);
    }

    Component {
        id: selectComponent

        Scroller {
            width: 300
            height: 400
            contentHeight: 3000

            Scroller {
                y: 1000
                width: 300
                height: 390
                contentHeight: 2000

                Repeater {
                    model: 25

                    Select {
                        required property int index

                        objectName: `select${index}`
                        y: index * 60
                        width: 200
                        options: [{ text: "one", value: 1 }, { text: "two", value: 2 }]
                        currentIndex: 0
                    }
                }
            }
        }
    }

    function test_a_list_opened_while_its_field_settles_stands_at_the_field_once_all_is_at_rest() {
        view = createTemporaryObject(selectComponent, testCase);
        waitForRendering(view);
        const field = findChild(view, "select1");
        const inner = Reveal.scrollerOf(field);
        view.contentY = 1000;
        for (const scroller of [view, inner]) {
            scroller.elastic.answer(100, 100);
            scroller.elastic.step(20);
        }
        verify(inner.elastic.running && view.elastic.running);
        field.forceActiveFocus();
        keyClick(Qt.Key_Space);
        const list = findChild(field, "list");
        verify(list.open);
        const left = () => list.mapToItem(field, 0, 0).y;
        const opened = left();
        tryVerify(() => !inner.elastic.running && !view.elastic.running);
        compare(left(), opened);
    }

    function test_a_finger_s_tap_while_the_rows_were_settling_counts() {
        const at = makeSettlingTaps();
        const finger = touchEvent(view);
        finger.press(0, view, 100, at.y).commit();
        wait(150);
        finger.release(0, view, 100, at.y).commit();
        compare(testCase.pressed, at.row.index);
        tryVerify(() => !view.elastic.running);
    }

    function test_a_click_while_the_wheel_still_turns_keeps_the_rows_where_the_scroll_ends() {
        const at = makeSettlingTaps();
        mousePress(view, 100, at.y);
        view.elastic.answer(5, 5);
        const before = shiftOf(at.row);
        tryVerify(() => shiftOf(at.row) !== before, 1000, "the scroll goes on");
        wait(50);
        const held = shiftOf(at.row);
        wait(100);
        compare(shiftOf(at.row), held);
        verify(held < -1);
        mouseRelease(view, 100, at.y);
        tryVerify(() => !view.elastic.running);
    }

    function test_a_drag_that_begins_on_a_settling_row_leaves_nothing_shifted() {
        const at = makeSettlingTaps();
        mouseDrag(view, 60, at.y, 80, 0);
        compare(testCase.pressed, -1);
        tryVerify(() => !view.elastic.running);
        verify(rows().every(item => item.transform.length === 0));
    }

    function test_a_finger_that_scrolls_on_and_then_rests_lets_the_rows_settle() {
        const at = makeSettlingTaps();
        const finger = touchEvent(view);
        finger.press(0, view, 100, 300).commit();
        for (let y = 280; y > 100; y -= 20) {
            finger.move(0, view, 100, y).commit();
            wait(5);
        }
        verify(view.dragging);
        tryVerify(() => !view.elastic.running, 2000, "still down");
        finger.release(0, view, 100, 100).commit();
    }

    function test_any_button_held_keeps_the_settling_rows_where_they_show() {
        const at = makeSettlingTaps();
        const held = shiftOf(at.row);
        mousePress(view, 100, at.y, Qt.RightButton);
        wait(150);
        compare(shiftOf(at.row), held);
        mouseRelease(view, 100, at.y, Qt.RightButton);
        tryVerify(() => !view.elastic.running);
    }

    // Qt moves the content by half of what a finger pulls past the end.
    function test_a_pull_past_the_end_gives_as_much_as_a_wheel_asking_for_twice_what_shows() {
        const end = view.contentHeight - view.height;
        view.contentY = end;
        const last = rows()[rows().length - 1];
        view.elastic.answer(0, 40);
        view.elastic.step(16);
        const byWheel = shiftOf(last);
        verify(byWheel < -1);
        view.elastic.rest();
        view.contentY = end + 20;
        view.elastic.step(16);
        compare(shiftOf(last), byWheel);
        view.contentY = end;
    }

    function test_a_press_whose_release_never_comes_leaves_nothing_shifted_data() {
        return [
            { tag: "the rows go", lose: () => Array.from(findChild(view, "column").children).find(item => item instanceof Repeater).model = 0 },
            { tag: "the view hides", lose: () => view.visible = false },
            { tag: "the view is disabled", lose: () => view.enabled = false }
        ];
    }

    function test_a_press_whose_release_never_comes_leaves_nothing_shifted(data) {
        const at = makeSettlingTaps();
        mousePress(view, 100, at.y);
        data.lose();
        mouseRelease(testCase, 500, 450);
        tryVerify(() => !view.elastic.running, 2000);
    }

    function test_the_scrollbar_dragged_moves_the_rows_apart_and_its_end_does_not_give() {
        const bar = findChild(view, "scrollbar"), grip = findChild(view, "grip");
        const x = grip.mapToItem(view, 1, 0).x;
        mousePress(view, x, 5);
        let widest = 0;
        for (let y = 5; y < 100; y += 5) {
            mouseMove(view, x, y);
            wait(2);
            widest = Math.max(widest, ...growths(inSight()));
        }
        verify(widest > 0.5, `${widest} px at most`);
        mouseMove(view, x, 2000);
        tryVerify(() => !view.elastic.running);
        mouseMove(view, x, 2400);
        verify(!view.elastic.running);
        mouseRelease(view, x, 2400);
    }

    component Group: Column {
        required property int index

        objectName: `group${index}`

        Text {
            objectName: "title"
            text: "heading"
        }

        Column {
            objectName: "list"

            Repeater {
                model: 4

                Row {
                    height: 80
                }
            }
        }
    }

    Component {
        id: groupsComponent

        Scroller {
            width: 200
            height: 400
            contentHeight: groups.height

            Column {
                id: groups

                Repeater {
                    model: 6

                    Group {}
                }
            }
        }
    }

    function test_rows_and_the_headings_between_them_move_each_for_itself_and_the_boxes_around_them_stay() {
        view = createTemporaryObject(groupsComponent, testCase);
        waitForRendering(view);
        view.contentY = 150;
        scrollSteadily(1.8, 100, 4);
        const group = findChild(view, "group1");
        const list = findChild(group, "list");
        compare(group.transform.length + list.transform.length, 0);
        const parts = [findChild(group, "title"), ...Array.from(list.children).filter(item => item.height > 0)];
        const grown = growths(parts.map(item => ({ shift: shiftOf(item) })));
        compare(grown.length, 4);
        verify(grown.every(growth => growth > 0.5 && growth <= 10), `${grown}`);
    }

    function test_a_group_whose_rows_lie_in_a_box_that_clips_moves_as_one() {
        view = createTemporaryObject(groupsComponent, testCase);
        waitForRendering(view);
        const group = findChild(view, "group1");
        const list = findChild(group, "list");
        list.clip = true;
        view.contentY = 150;
        scrollSteadily(1.8, 100, 4);
        compare(group.transform.length, 1);
        compare(list.transform.length + list.children[0].transform.length, 0);
    }

    // The layer it fades in stands beside it among the column's children and is drawn with the row's own shift.
    function test_a_row_that_starts_to_fade_during_a_scroll_is_shifted_once_in_every_frame() {
        const fading = row(2);
        scrollSteadily(1.8, 40, 4);
        fading.opacity = 0.5;
        fading.layer.enabled = true;
        view.contentHeight += 1;
        for (let frame = 0; frame < 4; frame++) {
            scrollSteadily(1.8, 4, 4);
            const layers = rows().filter(item => item.objectName === "");
            compare(layers.length, 1);
            compare(layers[0].mapToItem(view, 0, 0).y, fading.mapToItem(view, 0, 0).y, "where its row shows, not twice as far");
        }
        verify(Math.abs(shiftOf(fading)) > 1);
    }

    Component {
        id: tileComponent

        Tile {
            y: 120
        }
    }

    function test_a_pressed_tile_stays_sunk_while_it_is_shifted_and_after() {
        const tile = createTemporaryObject(tileComponent, view.contentItem);
        const sinks = tile.transform[0];
        view.contentHeight += 1;
        scrollSteadily(1.8, 40, 4);
        compare(tile.transform.length, 2);
        compare(tile.transform[0], sinks);
        view.elastic.rest();
        compare(tile.transform.length, 1);
        compare(tile.transform[0], sinks);
    }

    Component {
        id: turnComponent

        PlaceTurn {}
    }

    // A place turns its rows with transforms of their own, in the same list as the shift.
    function test_a_place_that_turns_away_and_is_called_back_during_a_scroll_leaves_every_row_as_it_lies() {
        const turner = createTemporaryObject(turnComponent, testCase);
        const other = createTemporaryObject(listComponent, testCase);
        other.visible = false;
        scrollSteadily(1.8, 100, 4);
        turner.go(view, other, {});
        tryVerify(() => turner.elapsed > 40);
        scrollSteadily(1.8, 40, 4);
        verify(inSight().some(item => Math.abs(item.shift) > 1), "it still answers");
        turner.go(other, view, { back: true });
        view.elastic.answer(5, 5);
        tryVerify(() => !turner.running && !view.elastic.running);
        verify(view.visible);
        compare(rows().filter(item => item.transform.length > 0 || item.opacity < 1).length, 0);
    }

    // Other scrollers

    function test_a_scroll_too_slow_to_show_in_one_frame_still_opens_the_gaps() {
        view.contentY = 500;
        scrollSteadily(0.05, 400, 4);
        const [first] = inSight();
        fuzzyCompare(first.shift / first.middle, 10 * 0.05 / 1.8 * (1 - Math.exp(-400 / 70)) / 154, 1e-4);
    }

    function test_the_wheel_with_ctrl_is_no_scroll_and_gives_nothing_at_the_end() {
        view.contentY = view.contentHeight - view.height;
        mouseWheel(view, 100, 200, 0, -120, Qt.NoButton, Qt.ControlModifier);
        wait(20);
        verify(!view.elastic.running);
    }

    function test_a_view_that_hides_during_a_scroll_is_at_rest_at_once() {
        scrollSteadily(1.8, 100, 4);
        view.visible = false;
        verify(!view.elastic.running);
        verify(rows().every(item => item.transform.length === 0));
    }

    // Past its end Qt would stand still for a frame as a fast wheel turns back.
    function test_a_wheel_may_not_pull_the_view_past_its_end_and_a_finger_may() {
        compare(view.boundsBehavior, Flickable.DragOverBounds);
        view.contentY = 100;
        mouseWheel(view, 100, 200, 0, 120);
        compare(view.boundsBehavior, Flickable.StopAtBounds);
        tryVerify(() => !view.moving);
        compare(view.boundsBehavior, Flickable.DragOverBounds);
    }

    Component {
        id: rowOfTilesComponent

        Scroller {
            width: 300
            height: 100
            flickableDirection: Flickable.HorizontalFlick
            contentWidth: tiles.width
            contentHeight: height

            Item {
                id: tiles

                width: 2000
                height: 100

                Repeater {
                    model: 20

                    Rectangle {
                        required property int index

                        objectName: `tile${index}`
                        x: index * 100
                        width: 90
                        height: 90
                    }
                }
            }
        }
    }

    function test_a_focus_brought_into_view_sideways_lands_where_it_lies() {
        const strip = createTemporaryObject(rowOfTilesComponent, testCase);
        strip.elastic.parts = strip.contentItem.children[0];
        for (let i = 0; i < 50; i++) {
            strip.elastic.answer(8, 8);
            strip.elastic.step(4);
        }
        const target = findChild(strip, "tile3");
        verify(Math.abs(shiftOf(target)) > 1);
        Reveal.alongInto(strip, target, 6, 1700);
        compare(strip.contentX, target.x + target.width + 6 - strip.width);
        verify(!strip.elastic.running);
    }

    function test_a_menu_row_brought_into_view_lands_where_it_lies() {
        const menu = createTemporaryObject(menuComponent, testCase);
        menu.openAt(0);
        const list = findChild(menu, "scroller");
        for (let i = 0; i < 50; i++) {
            list.elastic.answer(8, 8);
            list.elastic.step(4);
        }
        const item = menu.items()[15];
        menu.reveal(item);
        verify(!list.elastic.running);
        compare(list.contentY, item.y + item.height - list.height);
    }

    function test_a_plain_wheel_over_a_section_that_scrolls_leaves_the_end_of_the_panorama_alone() {
        const panorama = makePanorama();
        panorama.scroller.contentX = panorama.scroller.contentWidth - panorama.width;
        const last = findChild(panorama, "section4");
        last.contentY = last.contentHeight - last.height;
        const at = last.mapToItem(panorama, 50, 200);
        panorama.handleWheel({ x: at.x, y: at.y, angleDelta: Qt.point(0, 0), pixelDelta: Qt.point(0, -80), modifiers: 0 }, 0);
        verify(!panorama.scroller.elastic.running);
    }

    Component {
        id: panoramaComponent

        Panorama {
            width: 600
            height: 400
            viewportHeight: 800
            placeWidth: 1400
        }
    }

    Component {
        id: sectionComponent

        Section {
            title: "section"

            Rectangle {
                objectName: "block"
                width: 100
                height: 900
            }
        }
    }

    function makePanorama(): var {
        const panorama = createTemporaryObject(panoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(panorama.sectionParent, { objectName: `section${k}`, sectionWidth: 260 + k % 2 * 100 });
        waitForRendering(panorama);
        return panorama;
    }

    function test_the_wheel_over_a_panorama_moves_its_sections_apart_sideways_and_its_end_gives() {
        const panorama = makePanorama();
        const sections = [0, 1, 2, 3, 4].map(k => findChild(panorama, `section${k}`));
        const e = dy => ({ x: 2, y: 395, angleDelta: Qt.point(0, 0), pixelDelta: Qt.point(0, -dy), modifiers: Qt.ShiftModifier });
        for (let i = 0; i < 10; i++) {
            panorama.handleWheel(e(40), i * 10);
            panorama.scroller.elastic.step(10);
        }
        const shifts = sections.map(section => ({ shift: shiftOf(section) }));
        verify(growths(shifts.slice(1, 3)).every(growth => growth > 0.5 && growth < 10), JSON.stringify(shifts));
        compare(sections[1].transform[0].y, 0, "sideways only");
        panorama.scroller.elastic.rest();
        panorama.scroller.contentX = panorama.scroller.contentWidth - panorama.width;
        panorama.handleWheel(e(200), 5000);
        panorama.scroller.elastic.step(70);
        verify(shiftOf(sections[4]) < -1, "gives");
    }

    // A gesture that began in a section stays there past its end (Rekta's wheel latch), so the section gives.
    function test_a_wheel_that_a_section_keeps_at_its_end_makes_the_section_give() {
        const panorama = makePanorama();
        const section = findChild(panorama, "section0");
        section.contentY = section.contentHeight - section.height - 10;
        const e = dy => ({ x: 100, y: 200, angleDelta: Qt.point(0, 0), pixelDelta: Qt.point(0, -dy), modifiers: 0 });
        verify(panorama.handleWheel(e(20), 0));
        compare(section.contentY, section.contentHeight - section.height);
        section.scroller.elastic.rest();
        verify(panorama.handleWheel(e(80), 10));
        section.scroller.elastic.step(70);
        verify(shiftOf(findChild(section, "blocks")) < -1);
        verify(!panorama.scroller.elastic.running, "the panorama stays");
    }

    Component {
        id: longListComponent

        LongList {
            width: 300
            height: 400
            rows: Array.from({ length: 5000 }, (_, i) => ({ text: `row ${i}`, icon: "" }))
        }
    }

    function test_a_long_list_moves_its_rows_apart_by_wheel_and_by_key_and_gives_at_its_end() {
        const list = createTemporaryObject(longListComponent, testCase);
        waitForRendering(list);
        const made = () => Array.from(list.scroller.contentItem.children).filter(item => item.turnsWhole && item.visible);
        const apart = () => Math.max(...made().map(item => Math.abs(shiftOf(item))));
        list.forceActiveFocus();
        for (let i = 0; i < 5; i++) {
            keyClick(Qt.Key_PageDown);
            list.elastic.step(16);
        }
        verify(apart() > 0.3, `${apart()}`);
        list.elastic.rest();
        for (let i = 0; i < 6; i++) {
            mouseWheel(list, 100, 200, 0, -120);
            wait(16);
        }
        verify(apart() > 0.3, `${apart()}`);
        list.elastic.rest();
        keyClick(Qt.Key_End);
        list.elastic.rest();
        keyClick(Qt.Key_Up);
        verify(!list.elastic.running, "a row in sight");
        keyClick(Qt.Key_Down);
        verify(!list.elastic.running, "the last row, not past it");
        keyClick(Qt.Key_Down);
        verify(list.elastic.running, "on at the end");
    }
}
