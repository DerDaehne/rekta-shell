pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "LongList"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1200
    height: 640

    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })

    // A coloured 20 × 20 square as PNG (the check has no SVG image plugin), as an app's own icon is coloured.
    readonly property string pinkIcon: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAIAAAAC64paAAAAGklEQVR4nGN4aTWLbMQwqnlU86jmUc0DqxkAreu3b+7dCC4AAAAASUVORK5CYII="

    function rowsOf(count: int): var {
        return Array.from({ length: count }, (_, i) => ({ text: `app ${i}`, icon: testCase.pinkIcon }));
    }

    Component {
        id: listComponent

        LongList {
            x: 20
            y: 20
            width: 400
            height: 10 * Tokens.controlHeight + Geometry.hairline
            rows: testCase.rowsOf(40)
            empty: "keine apps installiert."
        }
    }

    SignalSpy {
        id: shownSpy

        signalName: "shown"
    }

    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var list
    property var view
    // The default accent is ink and the words on it the ground; a test about the accent gives both colours of their own.
    property color inkLight
    property color textOnInkLight

    function initTestCase() {
        inkLight = Tokens.light.accent;
        textOnInkLight = Tokens.light.textOnAccent;
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        list = createTemporaryObject(listComponent, testCase);
        view = findChild(list, "view");
        shownSpy.target = list;
        shownSpy.clear();
        waitForRendering(list);
    }

    function cleanup() {
        Tokens.light.accent = inkLight;
        Tokens.light.textOnAccent = textOnInkLight;
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.density = "auto";
    }

    function row(index: int): var {
        return view.itemAtIndex(index);
    }

    function answer(row: Item): var {
        return findChild(row, "answer");
    }

    function test_rows_stand_at_the_density_s_row_height_on_hairlines_below_a_top_one() {
        for (const density of ["compact", "comfortable"]) {
            Prefs.density = density;
            waitForRendering(list);
            compare(row(0).height, Tokens.controlHeight, density);
            compare(row(1).mapToItem(list, 0, 0).y, Geometry.hairline + Tokens.controlHeight, density);
            const hairline = findChild(row(0), "hairline");
            compare(hairline.y + hairline.height, row(0).height, `${density}: the hairline under the row`);
            compare(hairline.color, Tokens.color.textContrastLow);
        }
        compare(list.children[0].height, Geometry.hairline, "the list's top border");
        compare(list.children[0].y, 0);
    }

    function test_a_row_holds_its_icon_in_the_lead_padding_and_its_text_space_m_beyond() {
        const icon = findChild(row(0), "icon");
        const words = findChild(row(0), "text");
        compare(icon.x, Geometry.listRowLead + Tokens.spaceS);
        compare(icon.width, Geometry.iconSize);
        compare(icon.y + icon.height / 2, row(0).height / 2);
        compare(words.x, icon.x + Geometry.iconSize + Tokens.spaceM);
        compare(words.x + words.width, row(0).width - Tokens.spaceS);
        compare(words.font.pixelSize, Tokens.fontSizeS);
        compare(words.text, "app 0");
        compare(words.elide, Text.ElideRight);
        compare(words.color, Tokens.color.textPrimary);
    }

    function test_a_picture_smaller_than_the_icon_field_stands_at_its_own_size_in_its_middle_and_a_larger_one_comes_down_to_it() {
        // Blue squares of 16 and 32px as PNG.
        const small = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAFklEQVR42mOwKvtAEmIY1TCqYfhqAAByVKAQbSDPuAAAAABJRU5ErkJggg==";
        const large = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR42mOwKvtAU8QwasGoBaMWjFowasGoBaMWjFowasGoBaMWDBULAIMpgFuqhFcIAAAAAElFTkSuQmCC";
        list.rows = [{ text: "small", icon: small }, { text: "large", icon: large }];
        for (const at of [0, 1])
            tryCompare(findChild(row(at), "icon"), "status", Image.Ready);
        const shown = at => {
            const picture = findChild(row(at), "picture");
            const field = findChild(row(at), "icon");
            const place = picture.mapToItem(field, 0, 0);
            return [place.x, place.y, picture.width, picture.height, field.width];
        };
        compare(shown(0), [2, 2, 16, 16, 20], "the small one in the middle of its 20px field");
        compare(shown(1), [0, 0, 20, 20, 20]);
        for (const at of [0, 1])
            compare(findChild(row(at), "text").x, Geometry.listRowLead + Tokens.spaceS + Geometry.iconSize + Tokens.spaceM, "the words keep their edge");
    }

    function test_only_the_rows_in_view_and_six_either_side_exist() {
        list.rows = rowsOf(10000);
        // Rows beyond the view come a moment later, as Qt makes them while idle.
        tryVerify(() => row(15) !== null, 1000, "six rows past the view");
        const made = view.contentItem.children.filter(item => item.turnsWhole === true);
        verify(made.length <= 10 + 6 + 1, `${made.length} rows made`);
        compare(row(30), null);
    }

    function test_a_click_chooses_the_row_and_shows_it() {
        mouseClick(row(2));
        compare(list.chosen, 2);
        compare(shownSpy.count, 1);
        compare(shownSpy.signalArguments[0][0], 2);
        tryCompare(findChild(row(2), "fill"), "color", Tokens.color.accent);
        tryCompare(findChild(row(2), "text"), "color", Tokens.color.textOnAccent);
        verify(findChild(row(2), "check").visible, "a checkmark at its leading edge");
        verify(!findChild(row(2), "hairline").visible, "text-contrast-low turns clear");
        verify(!findChild(row(1), "check").visible);
        compare(findChild(row(1), "fill").color.a, 0);
    }

    function test_the_checkmark_sits_space_xs_in_turned_against_the_clock() {
        mouseClick(row(0));
        const check = findChild(row(0), "check");
        compare(check.x, Tokens.spaceXs);
        compare(check.y, row(0).height / 2 - Geometry.listCheckRaise);
        compare(check.width, 10);
        compare(check.height, Geometry.listCheckHeight);
        compare(check.rotation, -45);
        compare(check.children[0].color, Tokens.color.textOnAccent);
    }

    function test_a_choice_holds_until_it_is_cleared() {
        mouseClick(row(3));
        mouseClick(row(5));
        compare(list.chosen, 5, "one row at a time");
        list.clear();
        compare(list.chosen, -1);
        tryCompare(findChild(row(5), "fill").color, "a", 0);
    }

    function test_a_pressed_row_tilts_toward_the_point_and_shrinks_then_comes_back() {
        const pressed = row(1);
        mousePress(pressed, pressed.width - 2, pressed.height / 2);
        verify(answer(pressed).held);
        verify(answer(pressed).x > 0.9);
        tryCompare(pressed, "sink", 1, Tokens.durationPress + 100);
        compare(pressed.tilt, Tokens.rowTilt);
        mouseRelease(pressed, pressed.width - 2, pressed.height / 2);
        tryCompare(pressed, "sink", 0, Tokens.durationShort + 200);
    }

    // Qt's curve renderer (Rekta's icons) and its distance-field text scale by the root of the determinant; with z
    // dropped it is 0, and on the GPU an icon in a row vanishes and its words smear.
    function test_its_turn_passes_z_through_so_its_determinant_is_never_zero_at_rest_or_pressed() {
        const pressed = row(1);
        const matrix = () => pressed.transform[0].matrix;
        compare(matrix().determinant(), 1, "at rest");
        mousePress(pressed, pressed.width - 2, 2);
        tryCompare(pressed, "sink", 1, Tokens.durationPress + 100);
        compare(matrix().row(2), Qt.vector4d(0, 0, 1, 0));
        const rad = Math.PI / 180;
        const scale = Tokens.rowPressScale;
        fuzzyCompare(matrix().determinant(), scale ** 2 * Math.cos(answer(pressed).y * pressed.tilt * rad) * Math.cos(answer(pressed).x * pressed.tilt * rad), 1e-6);
        mouseRelease(pressed, pressed.width - 2, 2);
        tryCompare(pressed, "sink", 0, Tokens.durationShort + 200);
    }

    function test_a_press_eases_in_over_press_and_back_over_short() {
        const ticks = Glide.ticks(testCase);
        const pressed = row(1);
        const steps = Glide.record(pressed, "sink");
        const down = Date.now();
        mousePress(pressed);
        tryVerify(() => pressed.sink === 1, Tokens.durationPress * 3, "it has sunk");
        const sinking = steps.splice(0);
        const released = Date.now();
        mouseRelease(pressed);
        tryVerify(() => pressed.sink === 0, Tokens.durationShort * 3, "it is back");
        const inStray = Glide.strayOf([{ steps: sinking, from: 0, to: 1 }], Tokens.durationPress, easeBase, down, ticks);
        verify(inStray < 0.06, `it eases in over duration-press, not jumps: off by ${inStray}`);
        const backStray = Glide.strayOf([{ steps, from: 1, to: 0 }], Tokens.durationShort, easeBase, released, ticks);
        verify(backStray < 0.06, `and back over duration-short: off by ${backStray}`);
    }

    function test_under_reduced_motion_a_press_only_shrinks() {
        Prefs.motion = "off";
        const pressed = row(1);
        mousePress(pressed, 2, 2);
        compare(pressed.sink, 1);
        compare(pressed.tilt, 0);
        mouseRelease(pressed, 2, 2);
    }

    function test_dragging_off_a_row_lets_it_go_and_chooses_nothing() {
        const pressed = row(1);
        mousePress(pressed, 50, 10);
        mouseMove(pressed, 50 + Geometry.pressSlopMouse + 2, 10);
        verify(!answer(pressed).held);
        mouseRelease(pressed, 50 + Geometry.pressSlopMouse + 2, 10);
        compare(shownSpy.count, 0);
    }

    function test_a_pointer_s_way_counts_on_the_screen_however_far_the_row_has_sunk_under_it() {
        const pressed = row(1);
        const at = pressed.mapToItem(testCase, pressed.width - 2, pressed.height / 2);
        mousePress(testCase, at.x, at.y);
        tryVerify(() => pressed.sink === 1, 5000, "it has sunk");
        mouseMove(testCase, at.x + Geometry.pressSlopMouse, at.y);
        verify(answer(pressed).held, "the slop outwards is still a press");
        mouseMove(testCase, at.x - Geometry.pressSlopMouse - 1, at.y);
        verify(!answer(pressed).held, "past the slop inwards it gives up");
        mouseRelease(testCase, at.x - Geometry.pressSlopMouse - 1, at.y);
        compare(shownSpy.count, 0);
    }

    function test_hover_tints_a_row() {
        mouseMove(row(4), 50, 10);
        tryVerify(() => findChild(row(4), "tint").lit);
        compare(findChild(row(4), "tint").color, Tokens.color.hover);
        verify(!findChild(row(3), "tint").lit);
    }

    function test_the_list_is_one_tab_stop_whose_active_row_shows_the_ring_inside() {
        verify(list.activeFocusOnTab);
        list.forceActiveFocus();
        compare(list.active, 0, "the keys start at the first row in view");
        verify(findChild(list, "view").activeFocus);
        const rings = item => item.children.filter(child => child.border !== undefined && child.border.width === Geometry.focusRingWidth && child.visible);
        compare(rings(row(0)).length, 1);
        compare(rings(row(0))[0].width, row(0).width, "a 2px ring 2px inside, flush with the row's edges");
        compare(rings(row(0))[0].border.color, Tokens.color.focus);
        compare(rings(row(1)).length, 0);
        compare(rings(list).length, 1, "and the list its own, outside");
        list.focus = false;
        testCase.forceActiveFocus();
        compare(rings(row(0)).length, 0, "only while the list has the focus");
    }

    function test_on_the_chosen_row_the_ring_takes_the_fill_s_text_colour_and_elsewhere_the_accent() {
        Prefs.theme = "light";
        Tokens.light.accent = "#1f5fd1";
        Tokens.light.textOnAccent = "#fffbe0";
        mouseClick(row(0));
        list.forceActiveFocus();
        const ring = findChild(row(0), "ring");
        verify(ring.visible);
        compare(ring.border.color, Qt.color("#fffbe0"), "it would sink into the accent fill");
        keyClick(Qt.Key_Down);
        const next = findChild(row(1), "ring");
        verify(next.visible);
        compare(next.border.color, Qt.color("#1f5fd1"), "the ring is the accent");
    }

    function test_scrolled_down_the_keys_start_from_the_first_row_in_view() {
        view.contentY = 12 * Tokens.controlHeight;
        list.forceActiveFocus();
        compare(list.active, 12);
    }

    function test_arrows_page_keys_home_and_end_move_the_active_row_and_scroll_it_into_view() {
        list.forceActiveFocus();
        keyClick(Qt.Key_Down);
        compare(list.active, 1);
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Up);
        compare(list.active, 0, "it stops at the first row");
        keyClick(Qt.Key_PageDown);
        compare(list.active, 9, "a page is the rows in view less one");
        keyClick(Qt.Key_End);
        compare(list.active, 39);
        const last = row(39);
        const top = last.mapToItem(view, 0, 0).y;
        verify(top >= 0 && top + last.height <= view.height, `whole in view at ${top}`);
        keyClick(Qt.Key_PageUp);
        compare(list.active, 30);
        keyClick(Qt.Key_Home);
        compare(list.active, 0);
        compare(view.contentY, 0);
        compare(list.chosen, -1, "moving chooses nothing");
    }

    // Where a row shows in the view, its shift included.
    function topOf(index: int): real {
        return row(index).mapToItem(view, 0, 0).y;
    }

    // How far the row farthest off its place is.
    function farthestShift(): real {
        const shifts = list.rows.map((_, i) => row(i) ? Math.abs(topOf(i) + view.contentY - row(i).y) : 0);
        return Math.max(...shifts);
    }

    // One frame of 16 ms without the event loop, in which the active row shows whole; returns how far the rows are moved.
    function stepWithActiveRowWhole(what: string): real {
        list.elastic.step(16);
        const top = topOf(list.active);
        verify(top >= 0 && top + Tokens.controlHeight <= view.height, `${what}: row ${list.active} whole in view at ${top}`);
        return farthestShift();
    }

    function test_the_row_a_key_led_to_stays_whole_in_view_while_the_gaps_stretch_and_the_end_gives_data() {
        return [
            { tag: "to the last row", keys: [Qt.Key_End] },
            { tag: "to the first row", start: 39, keys: [Qt.Key_Home] },
            { tag: "page by page down", keys: [Qt.Key_PageDown, Qt.Key_PageDown, Qt.Key_PageDown] },
            { tag: "page by page up", start: 39, keys: [Qt.Key_PageUp, Qt.Key_PageUp, Qt.Key_PageUp] },
            { tag: "on past the last row and a page back", start: 39, keys: [Qt.Key_Down, Qt.Key_Down, Qt.Key_PageUp] },
            { tag: "on past the first row and a page back", keys: [Qt.Key_Up, Qt.Key_Up, Qt.Key_PageDown] }
        ];
    }

    function test_the_row_a_key_led_to_stays_whole_in_view_while_the_gaps_stretch_and_the_end_gives(data) {
        Prefs.motion = "on";
        list.moveTo(data.start ?? 0);
        list.elastic.rest();
        const shifts = data.keys.map(key => {
            list.moveTo(list.target(key));
            return stepWithActiveRowWhole("as the key lands");
        });
        verify(Math.max(...shifts) > 0.3, `premise: the rows moved, by ${shifts}`);
        for (let i = 0; i < 100 && list.elastic.running; i++)
            stepWithActiveRowWhole(`${i} frames on`);
        verify(!list.elastic.running, "all at rest");
        compare(farthestShift(), 0);
    }

    // The list goes on by the wheel after a key: the row the key led to leaves the view and draws no other along.
    function test_scrolled_away_from_the_row_a_key_led_to_the_rows_stay_within_the_gaps_of_a_view() {
        Prefs.motion = "on";
        list.moveTo(20);
        for (let i = 0; i < 20; i++) {
            view.contentY -= 16;
            list.elastic.answer(-16, -16);
            list.elastic.step(8);
        }
        verify(20 * Tokens.controlHeight > view.contentY + view.height, "premise: out of view");
        const most = view.height / Tokens.controlHeight * Tokens.scrollGap;
        verify(farthestShift() > 1 && farthestShift() <= most, `${farthestShift()} of ${most}`);
    }

    function test_once_all_is_at_rest_a_wheel_opens_the_gaps_from_the_middle_again() {
        Prefs.motion = "on";
        list.moveTo(12);
        for (let i = 0; i < 100 && list.elastic.running; i++)
            list.elastic.step(16);
        verify(!list.elastic.running);
        view.contentY -= 16;
        list.elastic.answer(-16, -16);
        list.elastic.step(8);
        const shiftOf = index => topOf(index) + view.contentY - row(index).y;
        verify(shiftOf(11) > 0.2, `a row low in the view moves down: ${shiftOf(11)}`);
        verify(shiftOf(3) < -0.2, `one high in it moves up: ${shiftOf(3)}`);
    }

    function test_enter_and_space_press_and_choose_the_active_row() {
        list.forceActiveFocus();
        keyClick(Qt.Key_Down);
        keyPress(Qt.Key_Return);
        verify(answer(row(1)).held, "it sinks");
        compare(list.chosen, 1);
        compare(shownSpy.count, 1);
        keyRelease(Qt.Key_Return);
        tryVerify(() => !answer(row(1)).held, Tokens.durationPress + 100, "and lets go once the sink has played");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Space);
        compare(list.chosen, 2);
        compare(shownSpy.count, 2);
    }

    function test_while_loading_the_line_runs_after_busy_delay_over_still_placeholders() {
        list.rows = [];
        list.loading = true;
        const ghosts = findChild(list, "ghosts");
        const busy = findChild(list, "busy");
        verify(ghosts.visible);
        verify(!busy.shown, "not before busy-delay");
        tryVerify(() => busy.shown, Tokens.durationBusyDelay + 200);
        compare(busy.y, 0, "on the first hairline");
        compare(busy.height, Geometry.busyLineHeight);
        const ghost = ghosts.children[0];
        compare(ghost.height, Tokens.controlHeight);
        const bar = ghost.children[0];
        compare(bar.width, Geometry.ghostWidth * Tokens.fontSizeS);
        compare(bar.height, Geometry.ghostHeight * Tokens.fontSizeS);
        compare(bar.color, Tokens.color.surface);
        compare(bar.radius, 0);
        verify(ghosts.children.filter(item => item.turnsWhole === true).length >= 10, "as many as fill the list");
        verify(!findChild(list, "empty").visible);
        list.rows = rowsOf(3);
        list.loading = false;
        verify(!ghosts.visible);
        verify(row(2) !== null);
    }

    function test_without_rows_the_list_says_what_is_empty_on_its_first_hairline() {
        list.rows = [];
        const empty = findChild(list, "empty");
        verify(empty.visible);
        compare(empty.text, "keine apps installiert.");
        compare(empty.color, Tokens.color.textContrastHigh);
        compare(empty.y, Geometry.hairline + Tokens.spaceM);
        keyClick(Qt.Key_Down);
        compare(list.active, -1);
    }

    function test_a_place_change_turns_each_row_as_one_part_and_the_list_as_a_scroller() {
        verify(row(0).turnsWhole);
        verify(!list.turnsWhole);
    }

    Component {
        id: sheetComponent

        Rectangle {
            width: testCase.width
            height: 4 * Tokens.controlHeight + 2 * Tokens.spaceL + Geometry.hairline
            color: Tokens.color.bg

            Row {
                x: Tokens.spaceL
                y: Tokens.spaceL
                spacing: Tokens.spaceL

                LongList {
                    objectName: "rows"
                    width: 360
                    height: 4 * Tokens.controlHeight + Geometry.hairline
                    rows: testCase.rowsOf(6).map((row, i) => ({ text: i === 3 ? "a name far too long for its row, cut at its end" : row.text, icon: row.icon }))
                }

                LongList {
                    objectName: "loading"
                    width: 360
                    height: 4 * Tokens.controlHeight + Geometry.hairline
                    loading: true
                }

                LongList {
                    objectName: "empty"
                    width: 360
                    height: 4 * Tokens.controlHeight + Geometry.hairline
                    rows: []
                    empty: "keine apps installiert."
                }
            }
        }
    }

    // A list with a chosen row, the active row in the ring, a hovered and a pressed row; one loading, one empty.
    function test_contact_sheet() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            for (const density of ["compact", "comfortable"]) {
                Prefs.theme = theme;
                Prefs.density = density;
                const sheet = createTemporaryObject(sheetComponent, testCase);
                const rows = findChild(sheet, "rows");
                const sheetView = findChild(rows, "view");
                findChild(sheet, "loading").forceActiveFocus();
                rows.forceActiveFocus();
                rows.chosen = 0;
                keyClick(Qt.Key_Down);
                mouseMove(sheetView.itemAtIndex(2), 40, 10);
                sheetView.itemAtIndex(3).press(1, -1);
                wait(Tokens.durationShort + Tokens.durationBusyDelay);
                waitForRendering(sheet);
                grabImage(sheet).save(`longlist-sheet-${theme}-${density}.png`);
                verify(rows.active === 1, `${theme} ${density}`);
            }
        }
    }
}
