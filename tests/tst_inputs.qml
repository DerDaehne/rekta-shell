pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import DBusCounterpart
import Rekta
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "Inputs"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1000
    height: 1200

    Component {
        id: toggleComponent

        Toggle {
            label: "wifi"
        }
    }

    Component {
        id: toggleRowComponent

        Item {
            width: 400
            height: 200

            Toggle {
                objectName: "row"
                x: 40
                y: 40
                width: 300
                asRow: true
                label: "dark"
            }
        }
    }

    Component {
        id: sliderComponent

        Slider {
            width: 300
            label: "volume"
            from: 0
            to: 100
            stepSize: 1
            value: 40
        }
    }

    Component {
        id: segmentsComponent

        Segments {
            options: ["light", "dark", "system"]
        }
    }

    Component {
        id: fieldComponent

        Field {
            width: 300
            label: "name"
            placeholder: "your name"
            hint: "as it appears on screen"
        }
    }

    Component {
        id: sheetComponent

        // Every input on the current theme's ground, in each state worth seeing.
        Rectangle {
            width: 480
            height: column.height + 2 * Tokens.spaceL
            color: Tokens.color.bg

            Column {
                id: column

                x: Tokens.spaceL
                y: Tokens.spaceL
                width: parent.width - 2 * Tokens.spaceL
                spacing: Tokens.spaceL

                Toggle { label: "wifi" }
                Toggle { label: "bluetooth"; checked: true }
                Toggle { label: "airplane"; checked: true; disabledReason: "set by the administrator" }
                Slider { width: parent.width; label: "volume"; from: 0; to: 100; stepSize: 1; value: 40; valueText: `${value}%` }
                Slider { width: parent.width; label: "brightness"; value: 0.7; disabledReason: "no backlight" }
                Segments { options: ["light", "dark", "system"]; currentIndex: 1 }
                Segments { options: ["left", "right"]; disabledReason: "one output only" }
                Toggle { width: 170; label: "file"; disabledReason: "the file cannot be read right now" }
                Segments { width: 220; options: ["twice", "like rekta"]; disabledReason: "the file cannot be read right now" }
                Field { objectName: "focused"; width: parent.width; label: "name"; placeholder: "your name"; hint: "as it appears on screen" }
                Field { width: parent.width; label: "nickname"; optional: true; text: "rk" }
                Field { width: parent.width; label: "port"; text: "80a"; error: "only digits" }
                Field { width: parent.width; label: "host"; text: "localhost"; disabledReason: "set by the network" }
            }
        }
    }

    // The default accent is ink, the same colour as the text, and the words on it the ground; tests about the accent give
    // both colours of their own.
    property color inkLight
    property color inkDark
    property color textOnInkLight
    property color textOnInkDark

    function initTestCase() {
        inkLight = Tokens.light.accent;
        inkDark = Tokens.dark.accent;
        textOnInkLight = Tokens.light.textOnAccent;
        textOnInkDark = Tokens.dark.textOnAccent;
    }

    function useColourfulAccent() {
        Tokens.light.accent = "#1f5fd1";
        Tokens.dark.accent = "#7fb0ff";
        Tokens.light.textOnAccent = "#fffbe0";
        Tokens.dark.textOnAccent = "#00113a";
    }

    function optionsOf(segments) {
        return Array.from(findChild(segments, "options").children).filter(child => child.modelData !== undefined);
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.density = "auto";
        Tokens.light.accent = inkLight;
        Tokens.dark.accent = inkDark;
        Tokens.light.textOnAccent = textOnInkLight;
        Tokens.dark.textOnAccent = textOnInkDark;
    }

    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })
    readonly property easingCurve easeLanding: ({ type: Easing.Bezier, bezierCurve: Tokens.easeLanding })

    // The shift the refused input waves by.
    function nudge(field: Item): var {
        return findChild(field, "box").transform[0];
    }

    function test_a_refused_field_waves_once_16px_towards_its_trailing_edge_and_lands_back() {
        Prefs.motion = "on";
        const field = createTemporaryObject(fieldComponent, testCase);
        const shift = nudge(field);
        const ticks = Glide.ticks(testCase);
        const steps = Glide.record(shift, "x");
        const since = Date.now();
        field.refuse();
        compare(findChild(field, "label").mapToItem(field, 0, 0).x, 0, "the label stays");
        const wave = findChild(field, "wave");
        tryVerify(() => !wave.running, 5000);
        compare(shift.x, 0);
        const turn = steps.findIndex(step => step.value === 16);
        verify(turn >= 0, "it reaches 16px");
        const out = steps.slice(0, turn + 1);
        const back = steps.slice(turn + 1);
        const outStray = Glide.strayOf([{ steps: out, from: 0, to: 16 }], 100, easeBase, since, ticks);
        verify(outStray < 0.08, `out over duration-press, off by ${outStray}`);
        const backStray = Glide.strayAfter(steps[turn], [{ steps: back, from: 16, to: 0 }], 250, easeLanding, ticks);
        verify(backStray < 0.08, `back over duration-short, off by ${backStray}`);
        verify(back.every((step, i) => i === 0 || step.value <= back[i - 1].value), "never a shake");
    }

    function test_a_field_refused_again_on_its_way_waves_from_where_it_stands() {
        Prefs.motion = "on";
        const field = createTemporaryObject(fieldComponent, testCase);
        const shift = nudge(field);
        field.refuse();
        tryVerify(() => shift.x > 0, 5000);
        const stood = shift.x;
        const steps = Glide.record(shift, "x");
        field.refuse();
        compare(shift.x, stood, "no jump");
        tryVerify(() => steps.length > 0, 5000);
        verify(steps[0].value >= stood, `on from ${stood}, not ${steps[0].value}`);
        tryVerify(() => !findChild(field, "wave").running, 5000);
        compare(shift.x, 0);
    }

    function test_the_error_arrives_once_from_8px_above_and_new_words_do_not_move_it() {
        Prefs.motion = "on";
        const field = createTemporaryObject(fieldComponent, testCase);
        const line = findChild(field, "line");
        compare(line.opacity, 1, "the hint stands from the first");
        const waved = Glide.record(nudge(field), "x");
        const ticks = Glide.ticks(testCase);
        const steps = Glide.record(line, "arrival");
        const since = Date.now();
        field.error = "only digits";
        tryVerify(() => steps.length > 1, 5000);
        fuzzyCompare(line.transform[0].y, -8 * (1 - line.arrival), 0.001);
        compare(line.opacity, line.arrival);
        tryVerify(() => !findChild(line, "arriving").running, 5000);
        const stray = Glide.strayOf([{ steps, from: 0, to: 1 }], 400, easeLanding, since, ticks);
        verify(stray < 0.08, `over duration-moderate on ease-landing, off by ${stray}`);
        compare(waved.length, 0, "a check while someone types brings no wave");
        field.error = "only digits, please";
        compare(findChild(line, "arriving").running, false);
        compare(line.opacity, 1);
        field.refuse();
        compare(findChild(line, "arriving").running, false, "refused again, only the field waves");
        field.error = "";
        compare(findChild(line, "arriving").running, false, "the hint is back at once");
        field.error = "only digits";
        verify(findChild(line, "arriving").running, "a new error arrives again");
    }

    function test_a_field_made_with_an_error_shows_it_standing() {
        Prefs.motion = "on";
        const field = createTemporaryObject(fieldComponent, testCase, { error: "only digits" });
        verify(!findChild(field, "arriving").running);
        compare(findChild(field, "line").opacity, 1);
    }

    function test_under_reduced_motion_a_refusal_stands_at_once_without_a_wave() {
        Prefs.motion = "off";
        const field = createTemporaryObject(fieldComponent, testCase);
        const steps = Glide.record(nudge(field), "x");
        field.error = "only digits";
        field.refuse();
        compare(findChild(field, "line").opacity, 1);
        verify(!findChild(field, "arriving").running);
        verify(!findChild(field, "wave").running);
        compare(steps.length, 0);
    }

    function test_a_screen_reader_gets_the_sentence_of_a_refusal_once() {
        Prefs.motion = "on";
        const field = createTemporaryObject(fieldComponent, testCase);
        const input = findChild(field, "input");
        const heard = [];
        input.Accessible.descriptionChanged.connect(() => heard.push(input.Accessible.description));
        field.error = "only digits";
        field.refuse();
        tryVerify(() => !findChild(field, "arriving").running && !findChild(field, "wave").running, 5000);
        compare(heard, ["only digits"]);
    }

    function test_a_toggle_switches_on_click_and_space_and_says_its_state() {
        const toggle = createTemporaryObject(toggleComponent, testCase);
        const word = findChild(toggle, "word");
        compare(word.text, "off");
        mouseClick(toggle);
        verify(toggle.checked);
        compare(word.text, "on");
        compare(toggle.Accessible.checked, true);
        verify(Accessible.Switch !== undefined);
        compare(toggle.Accessible.role, Accessible.Switch);
        toggle.forceActiveFocus();
        keyClick(Qt.Key_Space);
        verify(!toggle.checked);
        compare(word.text, "off");
    }

    function test_an_on_toggle_fills_in_ink_inside_a_two_pixel_frame_whatever_the_accent() {
        useColourfulAccent();
        const toggle = createTemporaryObject(toggleComponent, testCase);
        const track = findChild(toggle, "track");
        const fill = findChild(toggle, "fill");
        const thumb = findChild(toggle, "thumb");
        compare(track.border.width, 2);
        compare(track.border.color, Tokens.color.textPrimary);
        compare(thumb.color, Tokens.color.textPrimary);
        compare(fill.width, 0);
        toggle.checked = true;
        compare(fill.color, Tokens.color.textPrimary);
        tryCompare(fill, "width", 46 - 2 * 4 - 14);
        tryCompare(thumb, "x", 46 - 12);
    }

    function test_the_toggle_label_stands_two_gaps_from_the_frame() {
        const toggle = createTemporaryObject(toggleComponent, testCase);
        const label = findChild(toggle, "label");
        const track = findChild(toggle, "track");
        fuzzyCompare(track.x - (label.x + label.contentWidth), 2 * Tokens.spaceS, 1);
    }

    function test_a_toggle_as_a_row_has_its_name_at_the_leading_edge_and_the_switch_and_its_word_at_the_trailing_one() {
        const row = findChild(createTemporaryObject(toggleRowComponent, testCase), "row");
        const placed = name => findChild(row, name).mapToItem(row, 0, 0).x;
        const word = findChild(row, "word");
        compare(row.height, Tokens.controlHeight);
        compare(placed("label"), 0);
        compare(placed("word") + word.width, row.width);
        compare(placed("word") - placed("track"), Geometry.toggleWidth + Tokens.spaceS);
        row.label = "a name so long that it needs more than the one line it has beside the switch of its row";
        verify(findChild(row, "label").lineCount > 1, "a long name wraps");
        tryVerify(() => row.height === findChild(row, "label").height, 1000, "and the row grows with it");
        compare(placed("word") + word.width, row.width, "the switch stays at the end");
    }

    function test_a_toggle_row_given_no_width_is_as_wide_as_its_name_and_switch_need_whatever_its_reason_below() {
        const row = createTemporaryObject(toggleComponent, testCase, { asRow: true, label: "a name of several words" });
        const label = findChild(row, "label");
        const word = findChild(row, "word");
        compare(label.lineCount, 1, "its name stands on one line");
        compare(label.width, label.implicitWidth);
        compare(row.width, word.mapToItem(row, word.width, 0).x, "and nothing is left over");
        const width = row.width;
        row.disabledReason = "a reason that is a good deal longer than the name and the switch of the row";
        compare(row.width, width, "the reason wraps below");
    }

    function test_a_press_anywhere_on_a_toggle_row_switches_it_by_mouse_and_finger_also_a_slow_one() {
        const row = findChild(createTemporaryObject(toggleRowComponent, testCase), "row");
        let on = false;
        for (const x of [2, row.width / 2, row.width - 2]) {
            mouseClick(row, x, 2);
            compare(row.checked, on = !on, `mouse at ${x}`);
            const touch = touchEvent(row);
            touch.press(0, row, x, row.height - 2).commit();
            touch.release(0, row, x, row.height - 2).commit();
            compare(row.checked, on = !on, `finger at ${x}`);
        }
        mousePress(row, 2, 2);
        wait(Qt.styleHints.mousePressAndHoldInterval + 100);
        mouseRelease(row, 2, 2);
        verify(row.checked !== on, "a click held long");
    }

    // rekta.css:562–571: the whole row, and space-s past both its edges.
    function test_the_tint_and_the_focus_ring_of_a_toggle_row_take_in_the_whole_row_and_a_disabled_one_has_no_tint() {
        const scene = createTemporaryObject(toggleRowComponent, testCase);
        const row = findChild(scene, "row");
        const tint = findChild(row, "tint");
        const ring = findChild(row, "ring");
        const boxOf = item => {
            const box = item.mapToItem(row, 0, 0, item.width, item.height);
            return [box.x, box.y, box.width, box.height];
        };
        compare(tint.opacity, 0);
        mouseMove(row, 2, 2);
        tryCompare(tint, "opacity", 1);
        compare(boxOf(tint), [-Tokens.spaceS, 0, row.width + 2 * Tokens.spaceS, row.height]);
        mouseMove(scene, 1, 1);
        tryCompare(tint, "opacity", 0);
        const touch = touchEvent(row);
        touch.press(0, row, 5, 5).commit();
        tryCompare(tint, "opacity", 1, 1000, "a finger down tints it too");
        touch.release(0, row, 5, 5).commit();
        tryCompare(tint, "opacity", 0);
        row.forceActiveFocus(Qt.TabFocusReason);
        const reach = Geometry.focusRingOffset + Geometry.focusRingWidth;
        verify(ring.visible);
        compare(boxOf(ring), [-reach, -reach, row.width + 2 * reach, row.height + 2 * reach]);
        row.disabledReason = "no reason to switch it";
        const why = findChild(row, "why");
        compare(why.x, 0);
        verify(why.y >= Tokens.controlHeight, "its reason stands below the row");
        verify(row.height > Tokens.controlHeight, "premise: it takes room of its own");
        compare(boxOf(ring), [-reach, -reach, row.width + 2 * reach, Tokens.controlHeight + 2 * reach], "the ring stays around the row alone");
        const checked = row.checked;
        mouseMove(row, 3, 3);
        mouseClick(row, 3, 3);
        keyClick(Qt.Key_Space);
        wait(Tokens.durationShort * 2);
        compare(row.checked, checked, "disabled, it stays");
        compare(tint.opacity, 0, "without a tint");
        compare(findChild(row, "label").color, Tokens.color.disabled);
    }

    function test_space_held_down_switches_a_toggle_once() {
        const toggle = createTemporaryObject(toggleComponent, testCase);
        toggle.handleSpace({ isAutoRepeat: false });
        verify(toggle.checked);
        toggle.handleSpace({ isAutoRepeat: true });
        verify(toggle.checked);
    }

    function test_under_reduced_motion_a_toggle_jumps() {
        Prefs.motion = "off";
        const toggle = createTemporaryObject(toggleComponent, testCase);
        toggle.checked = true;
        compare(findChild(toggle, "fill").width, 46 - 2 * 4 - 14);
        compare(findChild(toggle, "thumb").x, 46 - 12);
    }

    function test_a_disabled_toggle_stays_and_says_why() {
        const toggle = createTemporaryObject(toggleComponent, testCase, { checked: true, disabledReason: "set by the administrator" });
        mouseClick(toggle);
        verify(toggle.checked, "a click changes nothing");
        compare(findChild(toggle, "track").border.color, Tokens.color.disabled);
        compare(findChild(toggle, "fill").color, Tokens.color.disabled, "on");
        compare(findChild(toggle, "thumb").color, Tokens.color.disabled);
        compare(findChild(toggle, "label").color, Tokens.color.disabled);
        compare(findChild(toggle, "word").color, Tokens.color.disabled);
        toggle.disabledReason = "";
        compare(findChild(toggle, "fill").color, Tokens.color.textPrimary);
        compare(findChild(toggle, "word").color, Tokens.color.textContrastHigh);
        toggle.disabledReason = "set by the administrator";
        toggle.checked = false;
        compare(findChild(toggle, "word").color, Tokens.color.disabled, "off");
        compare(findChild(toggle, "thumb").color, Tokens.color.disabled);
        const why = findChild(toggle, "why");
        const word = findChild(toggle, "word");
        compare(toggle.mapFromItem(why, 0, why.baselineOffset).y, toggle.mapFromItem(word, 0, word.baselineOffset).y, "the reason sits on the line of the word");
        compare(toggle.Accessible.description, "set by the administrator");
    }

    // The first handler under `item` that sets a cursor.
    function cursorOf(item) {
        const hover = item.data.find(child => child instanceof HoverHandler);
        if (hover)
            return hover.cursorShape;
        for (const child of item.children) {
            const found = cursorOf(child);
            if (found !== undefined)
                return found;
        }
        return undefined;
    }

    function test_segments_toggle_and_slider_show_the_hand_and_not_allowed_when_disabled() {
        for (const component of [segmentsComponent, toggleComponent, sliderComponent]) {
            const control = createTemporaryObject(component, testCase);
            compare(cursorOf(control), Qt.PointingHandCursor, `${control}`);
            control.disabledReason = "not now";
            compare(cursorOf(control), Qt.ForbiddenCursor, `${control}`);
            control.disabledReason = "";
            compare(cursorOf(control), Qt.PointingHandCursor, `${control}`);
        }
    }

    function test_segments_are_square_at_both_ends_and_the_ink_block_too() {
        const segments = createTemporaryObject(segmentsComponent, testCase);
        const slide = findChild(segments, "slide");
        for (const part of [slide, slide.chosen]) {
            compare(part.topLeftRadius, 0);
            compare(part.bottomLeftRadius, 0);
            compare(part.topRightRadius, 0);
            compare(part.bottomRightRadius, 0);
        }
    }

    function test_a_slider_follows_the_keys_within_its_range() {
        const slider = createTemporaryObject(sliderComponent, testCase);
        slider.forceActiveFocus();
        const expected = [
            [Qt.Key_Right, 41], [Qt.Key_Up, 42], [Qt.Key_Left, 41], [Qt.Key_Down, 40],
            [Qt.Key_PageUp, 50], [Qt.Key_PageDown, 40], [Qt.Key_End, 100], [Qt.Key_Right, 100],
            [Qt.Key_Home, 0], [Qt.Key_Left, 0]
        ];
        for (const [key, value] of expected) {
            keyClick(key);
            compare(slider.value, value, `after key ${key}`);
        }
    }

    function test_a_slider_steps_without_float_noise() {
        const slider = createTemporaryObject(sliderComponent, testCase, { to: 1, stepSize: 0.1, value: 0 });
        for (let i = 0; i < 3; i++)
            slider.setValue(slider.value + slider.stepSize);
        verify(slider.value === 0.3, `exactly 0.3, not ${slider.value}`);
    }

    function test_a_slider_fills_in_ink_to_its_value_whatever_the_accent_and_shows_it_in_tabular_figures() {
        useColourfulAccent();
        const slider = createTemporaryObject(sliderComponent, testCase);
        const track = findChild(slider, "track");
        const fill = findChild(slider, "fill");
        const output = findChild(slider, "output");
        compare(fill.width, track.width * 0.4);
        compare(fill.color, Tokens.color.textPrimary);
        compare(track.height, 6);
        compare(output.text, "40");
        verify(output.width >= 3.5 * output.font.pixelSize);
        compare(output.font.features["tnum"], 1);
        compare(slider.Accessible.description, "40");
    }

    function test_a_slider_keeps_its_thumb_under_the_pointer_and_takes_no_focus() {
        const slider = createTemporaryObject(sliderComponent, testCase);
        const track = findChild(slider, "track");
        const thumb = findChild(slider, "thumb");
        mousePress(track, 5 + 0.76 * (track.width - 10), 3);
        compare(slider.value, 76);
        verify(!slider.activeFocus, "only the keyboard brings the ring");
        mouseMove(track, track.width - 5, 3);
        compare(slider.value, 100);
        mouseMove(track, 5, 3);
        compare(slider.value, 0);
        compare(thumb.x, 0);
        mouseRelease(track, 5, 3);
    }

    function test_a_disabled_slider_ignores_the_keys_greys_its_thumb_fill_and_value_and_says_why() {
        useColourfulAccent();
        const slider = createTemporaryObject(sliderComponent, testCase, { disabledReason: "no backlight" });
        slider.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(slider.value, 40);
        const [thumb, track, fill, output] = ["thumb", "track", "fill", "output"].map(name => findChild(slider, name));
        compare(thumb.color, Tokens.color.disabled);
        compare(fill.color, Tokens.color.disabled, "the fill up to the value");
        compare(fill.width, track.width * 0.4);
        compare(track.color, Tokens.color.textContrastLow, "the empty track stays");
        compare(output.color, Tokens.color.disabled);
        slider.disabledReason = "";
        compare(thumb.color, Tokens.color.textPrimary, "enabled, it takes its colours back");
        compare(fill.color, Tokens.color.textPrimary);
        compare(output.color, Tokens.color.textPrimary);
        slider.disabledReason = "no backlight";
        const why = findChild(slider, "why");
        verify(why.visible);
        compare(why.text, "no backlight");
        verify(slider.height > Tokens.controlHeight);
    }

    function test_a_reason_the_value_already_says_stands_only_in_the_value() {
        const slider = createTemporaryObject(sliderComponent, testCase, { disabledReason: "muted", valueText: "muted" });
        verify(slider.disabled);
        compare(findChild(slider, "output").text, "muted");
        verify(!findChild(slider, "why").visible);
        compare(slider.height, Tokens.controlHeight);
        compare(slider.Accessible.description, "muted");
    }

    function test_segments_follow_the_keys_and_slide_the_ink_block_over_whatever_the_accent() {
        useColourfulAccent();
        const segments = createTemporaryObject(segmentsComponent, testCase);
        const slide = findChild(segments, "slide");
        const options = optionsOf(segments);
        compare(options.length, 3);
        compare(slide.x, options[0].x);
        compare(slide.color, Tokens.color.textPrimary);
        compare(options[0].border.color, Tokens.color.textPrimary);
        compare(Array.from(options[0].children).find(child => child.text !== undefined).color, Tokens.color.bg, "the chosen word");
        segments.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(segments.currentIndex, 1);
        verify(slide.x < options[1].x, "the block slides rather than jumps");
        tryCompare(slide, "x", options[1].x);
        keyClick(Qt.Key_Down);
        compare(segments.currentIndex, 2);
        keyClick(Qt.Key_Right);
        compare(segments.currentIndex, 2, "stops at the end");
        keyClick(Qt.Key_Left);
        compare(segments.currentIndex, 1);
        keyClick(Qt.Key_Up);
        compare(segments.currentIndex, 0);
        keyClick(Qt.Key_Left);
        compare(segments.currentIndex, 0, "stops at the start");
        keyClick(Qt.Key_End);
        compare(segments.currentIndex, 2);
        keyClick(Qt.Key_Home);
        compare(segments.currentIndex, 0);
    }

    function test_a_segment_is_as_wide_as_its_word_padding_and_frame() {
        const segments = createTemporaryObject(segmentsComponent, testCase);
        const option = optionsOf(segments)[0];
        const word = Array.from(option.children).find(child => child.text === "light");
        compare(option.width, word.implicitWidth + 2 * (Tokens.controlPadding + 2));
    }

    function test_segments_without_a_label_are_read_as_their_choice_alone_and_checked() {
        const segments = createTemporaryObject(segmentsComponent, testCase);
        compare(segments.Accessible.name, "light");
        compare(segments.Accessible.checked, true);
        segments.choose(2);
        compare(segments.Accessible.name, "system");
        compare(segments.Accessible.checked, true);
    }

    function test_a_screen_reader_s_press_and_toggle_on_an_option_choose_it_as_a_pointer_does() {
        const segments = createTemporaryObject(segmentsComponent, testCase);
        const chosen = [];
        segments.activated.connect(index => chosen.push(index));
        verify(AccessibleNodes.act(optionsOf(segments)[2], "Press"));
        compare(segments.currentIndex, 2);
        verify(AccessibleNodes.act(optionsOf(segments)[1], "Toggle"));
        compare(segments.currentIndex, 1);
        compare(chosen, [2, 1]);
    }

    function test_a_screen_reader_chooses_neither_a_disabled_option_nor_one_of_a_disabled_control() {
        const segments = createTemporaryObject(segmentsComponent, testCase, { disabledOptions: [2] });
        const chosen = [];
        segments.activated.connect(index => chosen.push(index));
        for (const action of ["Press", "Toggle"])
            AccessibleNodes.act(optionsOf(segments)[2], action);
        segments.disabledReason = "one output only";
        for (const action of ["Press", "Toggle"])
            AccessibleNodes.act(optionsOf(segments)[1], action);
        compare(segments.currentIndex, 0);
        compare(chosen, []);
    }

    function test_a_choice_from_outside_stands_still_also_after_one_made_here() {
        const segments = createTemporaryObject(segmentsComponent, testCase);
        const slide = findChild(segments, "slide");
        const options = optionsOf(segments);
        segments.choose(1);
        tryCompare(segments, "sliding", false, Tokens.durationShort * 2);
        segments.currentIndex = 2;
        compare(slide.x, options[2].x);
        compare(options[2].lit, true);
    }

    function test_the_chosen_label_turns_light_halfway() {
        const segments = createTemporaryObject(segmentsComponent, testCase);
        const options = optionsOf(segments);
        compare(options[0].lit, true);
        segments.choose(1);
        compare(options[0].lit, false, "the label left turns dark at once");
        compare(options[1].lit, false, "the chosen label waits");
        tryCompare(options[1], "lit", true, Tokens.durationShort);
    }

    function test_under_reduced_motion_segments_jump() {
        Prefs.motion = "off";
        const segments = createTemporaryObject(segmentsComponent, testCase);
        const options = optionsOf(segments);
        segments.choose(2);
        compare(findChild(segments, "slide").x, options[2].x);
        compare(options[2].lit, true);
    }

    function test_a_reason_that_fits_stands_beside_the_control_and_one_that_does_not_wraps_below_within_the_width() {
        const reason = "the file cannot be read right now, so nothing here can change until it can";
        for (const component of [toggleComponent, segmentsComponent]) {
            const wide = createTemporaryObject(component, testCase, { disabledReason: reason });
            const control = wide.children[0];
            const why = findChild(wide, "why");
            verify(why.x >= control.width, "wide: the reason stands beside the control");
            compare(why.height, why.contentHeight, "wide: the reason takes one line");
            compare(wide.implicitWidth, why.x + why.width, "wide: the control is as wide as both");

            const narrow = createTemporaryObject(component, testCase, { disabledReason: reason, width: control.width + 40 });
            const below = findChild(narrow, "why");
            compare(below.x, 0, "narrow: the reason starts at the control's edge");
            verify(below.y >= narrow.children[0].height, "narrow: the reason stands below the control");
            compare(below.width, narrow.width, "narrow: the reason is held to the width");
            verify(below.contentHeight > below.font.pixelSize * 1.5, "narrow: the reason wraps");
            compare(narrow.implicitHeight, below.y + below.height, "narrow: the control takes the room of the reason");
        }
    }

    function test_disabled_segments_grey_the_chosen_option_to_a_disabled_block_with_bg_words_and_say_why() {
        useColourfulAccent();
        const segments = createTemporaryObject(segmentsComponent, testCase, { disabledReason: "one output only" });
        const slide = findChild(segments, "slide");
        verify(slide.visible);
        compare(slide.color, Tokens.color.disabled);
        const options = optionsOf(segments);
        for (const option of options)
            compare(option.border.color, Tokens.color.disabled);
        const wordOf = option => Array.from(option.children).find(child => child.text !== undefined);
        compare(wordOf(options[0]).color, Tokens.color.bg, "the chosen word");
        compare(wordOf(options[1]).color, Tokens.color.disabled);
        compare(wordOf(options[2]).color, Tokens.color.disabled);
        const why = findChild(segments, "why");
        verify(why.visible);
        compare(why.text, "one output only");
        const first = Array.from(optionsOf(segments)[0].children).find(child => child.text === "light");
        compare(segments.mapFromItem(why, 0, why.baselineOffset).y, segments.mapFromItem(first, 0, first.baselineOffset).y, "the reason sits on the line of the words");
        segments.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(segments.currentIndex, 0);
    }

    function test_a_disabled_option_greys_its_frame_and_word_and_says_why_while_the_others_stay_ink() {
        useColourfulAccent();
        const segments = createTemporaryObject(segmentsComponent, testCase, { disabledOptions: [1], disabledOptionsReason: "dark needs a second screen" });
        const options = optionsOf(segments);
        const wordOf = option => Array.from(option.children).find(child => child.text !== undefined);
        compare(options[1].border.color, Tokens.color.disabled);
        compare(wordOf(options[1]).color, Tokens.color.disabled);
        compare(options[2].border.color, Tokens.color.textPrimary);
        compare(wordOf(options[2]).color, Tokens.color.textPrimary);
        compare(findChild(segments, "slide").color, Tokens.color.textPrimary, "the chosen option is still ink");
        verify(!options[1].enabled, "disabled to assistive technology");
        verify(options[0].enabled && options[2].enabled);
        verify(!segments.disabled, "the control itself still acts");
        const why = findChild(segments, "why");
        verify(why.visible);
        compare(why.text, "dark needs a second screen");
        compare(segments.Accessible.description, "dark needs a second screen");
        segments.disabledOptions = [];
        verify(!why.visible, "no reason without a disabled option");
        compare(segments.implicitWidth, findChild(segments, "options").width);
    }

    function test_the_keys_pass_over_a_disabled_option_and_stop_before_one_at_the_end() {
        const segments = createTemporaryObject(segmentsComponent, testCase, { disabledOptions: [1], disabledOptionsReason: "not now" });
        segments.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(segments.currentIndex, 2);
        keyClick(Qt.Key_Left);
        compare(segments.currentIndex, 0);
        keyClick(Qt.Key_End);
        compare(segments.currentIndex, 2);
        keyClick(Qt.Key_Home);
        compare(segments.currentIndex, 0);
        segments.disabledOptions = [2];
        keyClick(Qt.Key_End);
        compare(segments.currentIndex, 1);
        keyClick(Qt.Key_Right);
        compare(segments.currentIndex, 1, "nothing to choose beyond");
        segments.disabledOptions = [0];
        keyClick(Qt.Key_Home);
        compare(segments.currentIndex, 1, "nothing to choose before");
    }

    function test_a_press_on_a_disabled_option_chooses_nothing_and_shows_not_allowed_over_it_alone() {
        const segments = createTemporaryObject(segmentsComponent, testCase, { disabledOptions: [2], disabledOptionsReason: "not now" });
        waitForRendering(segments);
        const options = optionsOf(segments);
        let activations = 0;
        segments.activated.connect(() => activations++);
        mouseMove(options[2]);
        tryCompare(findChild(segments, "options").parent.data.find(child => child instanceof HoverHandler), "cursorShape", Qt.ForbiddenCursor);
        mouseClick(options[2]);
        compare(segments.currentIndex, 0);
        compare(activations, 0);
        segments.choose(2);
        compare(segments.currentIndex, 0, "not from code either");
        mouseMove(options[1]);
        tryCompare(findChild(segments, "options").parent.data.find(child => child instanceof HoverHandler), "cursorShape", Qt.PointingHandCursor);
        mouseClick(options[1]);
        compare(segments.currentIndex, 1);
    }

    function test_a_chosen_option_that_is_disabled_keeps_its_place_as_a_grey_block_with_bg_words() {
        const segments = createTemporaryObject(segmentsComponent, testCase, { currentIndex: 2, disabledOptions: [2], disabledOptionsReason: "not now" });
        const options = optionsOf(segments);
        const wordOf = option => Array.from(option.children).find(child => child.text !== undefined);
        const slide = findChild(segments, "slide");
        compare(slide.x, options[2].x);
        compare(slide.color, Tokens.color.disabled);
        compare(wordOf(options[2]).color, Tokens.color.bg);
        segments.forceActiveFocus();
        keyClick(Qt.Key_Left);
        compare(segments.currentIndex, 1, "the others can still be chosen");
        compare(slide.color, Tokens.color.textPrimary);
    }

    function test_a_disabled_option_s_reason_stands_beside_while_it_fits_and_below_within_the_width_else() {
        const reason = "the picture for this option is missing from the system, so it cannot be chosen now";
        const wide = createTemporaryObject(segmentsComponent, testCase, { disabledOptions: [2], disabledOptionsReason: reason });
        const why = findChild(wide, "why");
        verify(why.x >= findChild(wide, "options").width, "wide: the reason stands beside the options");
        compare(wide.implicitWidth, why.x + why.width, "wide: the control is as wide as both");

        const narrow = createTemporaryObject(segmentsComponent, testCase, { disabledOptions: [2], disabledOptionsReason: reason, width: findChild(wide, "options").width + 40 });
        const below = findChild(narrow, "why");
        verify(below.y >= findChild(narrow, "options").height, "narrow: the reason stands below the options");
        compare(narrow.implicitHeight, below.y + below.height, "narrow: the control takes the room of the reason");
    }

    function test_more_than_five_segments_warn() {
        ignoreWarning(/Segments: 6 options; more than five belong in a select/);
        createTemporaryObject(segmentsComponent, testCase, { options: ["a", "b", "c", "d", "e", "f"] });
    }

    function test_a_field_shows_its_placeholder_until_typed_into() {
        const field = createTemporaryObject(fieldComponent, testCase);
        const placeholder = findChild(field, "placeholder");
        verify(placeholder.visible);
        compare(placeholder.color, Tokens.color.textContrastMedium);
        mouseClick(findChild(field, "box"));
        keyClick(Qt.Key_R);
        compare(field.text, "r");
        verify(!placeholder.visible);
    }

    function test_an_optional_field_says_so_in_regular_and_a_required_one_carries_no_mark() {
        const field = createTemporaryObject(fieldComponent, testCase);
        const label = findChild(field, "label");
        const optional = findChild(field, "optional");
        compare(label.text, "name");
        compare(label.font.weight, Tokens.fontWeightSemibold);
        verify(!optional.visible);
        field.optional = true;
        verify(optional.visible);
        compare(optional.text, " (optional)");
        compare(optional.font.weight, Tokens.fontWeightRegular);
    }

    function test_an_error_replaces_the_hint_behind_the_error_square_and_thickens_the_border() {
        const field = createTemporaryObject(fieldComponent, testCase);
        const box = findChild(field, "box");
        const hint = findChild(field, "hint");
        const mark = findChild(field, "errorMark");
        compare(hint.text, "as it appears on screen");
        compare(box.border.width, 1);
        verify(!mark.visible);
        field.error = "only letters";
        compare(hint.text, "only letters");
        compare(hint.color, Tokens.color.textPrimary);
        compare(box.border.width, 2);
        verify(mark.visible);
        compare(mark.width, 8);
        compare(mark.y + mark.height, hint.baselineOffset, "it sits on the baseline");
        compare(mark.color, Tokens.color.statusErrorFull);
        tryCompare(box.border, "color", Tokens.color.statusErrorFull);
    }

    function test_a_disabled_field_is_read_only_and_says_why() {
        const field = createTemporaryObject(fieldComponent, testCase, { disabledReason: "set by the network", text: "host" });
        mouseClick(findChild(field, "box"));
        keyClick(Qt.Key_X);
        compare(field.text, "host");
        compare(findChild(field, "hint").text, "set by the network");
    }

    // The inputs follow the one current theme and density, so the sheet is drawn once per pair, the name field focused.
    function test_contact_sheet_of_inputs_in_both_themes_and_densities() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        Prefs.motion = "off";
        for (const theme of ["light", "dark"]) {
            for (const density of ["compact", "comfortable"]) {
                Prefs.theme = theme;
                Prefs.density = density;
                const sheet = createTemporaryObject(sheetComponent, testCase);
                findChild(findChild(sheet, "focused"), "input").forceActiveFocus();
                waitForRendering(sheet);
                grabImage(sheet).save(`inputs-sheet-${theme}-${density}.png`);
                verify(sheet.height > 0, `${theme} ${density}`);
                sheet.destroy();
            }
        }
    }
}
