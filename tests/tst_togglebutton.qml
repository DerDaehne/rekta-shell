pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "ToggleButton"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1000
    height: 600

    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })

    Component {
        id: buttonComponent

        ToggleButton {
            width: 2 * Tokens.tileUnit
            icon: "bell"
            text: "alerts"
        }
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    Component {
        id: sheetComponent

        // Off and on, with a value, focused, and disabled off and on, on the current theme's ground.
        Rectangle {
            width: grid.width + 2 * Tokens.spaceL
            height: grid.height + 2 * Tokens.spaceL
            color: Tokens.color.bg

            Grid {
                id: grid

                x: Tokens.spaceL
                y: Tokens.spaceL
                columns: 2
                spacing: Tokens.spaceS

                Repeater {
                    model: [
                        { name: "off", text: "bluetooth", icon: "bluetooth" },
                        { name: "on", text: "dunkel", icon: "theme", checked: true },
                        { name: "value", text: "wlan", icon: "wireless", checked: true, value: "Home" },
                        { name: "focused", text: "nicht stören", icon: "bell", checked: true },
                        { name: "long", text: "wlan", icon: "wireless", checked: true, value: "The network of the guest room upstairs" },
                        { name: "disabledOff", text: "bluetooth", icon: "bluetooth", disabledReason: "funk gesperrt" },
                        { name: "disabledOn", text: "wlan", icon: "wireless", checked: true, disabledReason: "funk gesperrt" }
                    ]

                    delegate: ToggleButton {
                        required property var modelData

                        objectName: modelData.name
                        width: Tokens.tileUnit + Tokens.tileUnit / 4
                        text: modelData.text
                        icon: modelData.icon
                        onWord: "an"
                        offWord: "aus"
                        checked: modelData.checked ?? false
                        value: modelData.value ?? ""
                        disabledReason: modelData.disabledReason ?? ""
                    }
                }
            }
        }
    }

    // The default accent is ink, the text colour, and on-accent is the ground; colour tests give both their own colour.
    property color inkLight
    property color textOnInkLight

    function initTestCase() {
        inkLight = Tokens.light.accent;
        textOnInkLight = Tokens.light.textOnAccent;
    }

    function init() {
        Prefs.theme = "light";
        Prefs.motion = "off";
        Tokens.light.accent = "#1f5fd1";
        Tokens.light.textOnAccent = "#fffbe0";
    }

    function cleanup() {
        Tokens.light.accent = inkLight;
        Tokens.light.textOnAccent = textOnInkLight;
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.density = "auto";
        Prefs.contrast = "system";
    }

    function make(properties: var): var {
        return createTemporaryObject(buttonComponent, testCase, properties ?? {});
    }

    function spy(target: var, signalName: string): var {
        return createTemporaryObject(spyComponent, testCase, { target, signalName });
    }

    function test_pressed_it_takes_an_ink_fill_with_ground_coloured_words_like_a_chosen_segment_whatever_the_accent() {
        const button = make({ checked: true });
        const fill = findChild(button, "fill");
        compare(fill.color, Tokens.color.textPrimary);
        compare(fill.opacity, 1);
        compare(findChild(button, "frame").border.color, Tokens.color.textPrimary);
        compare(findChild(button, "frame").border.width, Geometry.buttonBorder);
        compare(fill.radius, 0);
        for (const part of ["word", "state", "glyph"])
            compare(findChild(button, part).color, Tokens.color.bg, part);
    }

    function test_not_pressed_it_is_a_quiet_button_whose_words_darken_under_the_pointer() {
        const button = make();
        compare(findChild(button, "fill").opacity, 0, "no fill");
        compare(findChild(button, "frame").border.color, Qt.color("transparent"), "no frame");
        compare(findChild(button, "word").color, Tokens.color.textContrastHigh);
        compare(findChild(button, "glyph").color, Tokens.color.textContrastHigh);
        mouseMove(findChild(button, "box"));
        tryCompare(button, "hovered", true);
        compare(findChild(button, "word").color, Tokens.color.textPrimary);
        compare(findChild(button, "press").opacity, 1, "and the hover colour lies over it");
        compare(findChild(button, "press").color, Tokens.color.hover);
    }

    function test_under_more_contrast_not_pressed_it_is_framed_in_its_words_colour_and_pressed_in_ink() {
        Prefs.contrast = "more";
        const button = make();
        compare(findChild(button, "frame").border.color, Tokens.color.textContrastHigh, "not pressed");
        compare(findChild(button, "frame").border.width, Geometry.buttonBorder);
        button.checked = true;
        compare(findChild(button, "frame").border.color, Tokens.color.textPrimary, "pressed, the frame is the fill");
        button.checked = false;
        button.disabledReason = "funk gesperrt";
        compare(findChild(button, "frame").border.color, Tokens.color.disabled, "disabled and not pressed");
        Prefs.contrast = "system";
    }

    function test_a_press_sinks_it_to_row_press_scale_over_duration_press_and_back_at_the_same_pace() {
        Prefs.motion = "on";
        const button = make();
        const box = findChild(button, "box");
        compare(box.scale, 1);
        verify(!box.layer.enabled, "without a layer, so its words stay sharp");
        for (const [from, to, act] of [[1, Tokens.rowPressScale, () => mousePress(box)], [Tokens.rowPressScale, 1, () => mouseRelease(box)]]) {
            const ticks = Glide.ticks(testCase);
            const steps = Glide.record(box, "scale");
            const since = Date.now();
            act();
            tryVerify(() => box.scale === to, 1000);
            const stray = Glide.strayOf([{ steps, from, to }], Tokens.durationPress, easeBase, since, ticks);
            verify(stray < 0.08, `it moves along ease-base from ${from} to ${to}, off by ${stray}`);
        }
    }

    function test_a_disabled_one_does_not_sink_and_reduced_motion_sinks_at_once() {
        const box = findChild(make(), "box");
        mousePress(box);
        compare(box.scale, Tokens.rowPressScale);
        mouseRelease(box);
        compare(box.scale, 1);
        const disabled = findChild(make({ disabledReason: "funk gesperrt" }), "box");
        mousePress(disabled);
        compare(disabled.scale, 1);
        mouseRelease(disabled);
    }

    function test_a_press_switches_it_at_once_without_giving_focus() {
        const button = make();
        const toggled = spy(button, "toggled");
        mouseClick(findChild(button, "box"));
        verify(button.checked);
        compare(toggled.count, 1);
        verify(!button.activeFocus, "only the keyboard brings the ring");
        mouseClick(findChild(button, "box"));
        verify(!button.checked);
        compare(toggled.count, 2);
    }

    function test_space_and_enter_switch_it_and_a_held_key_switches_once() {
        const button = make();
        button.forceActiveFocus();
        keyClick(Qt.Key_Space);
        verify(button.checked);
        keyClick(Qt.Key_Return);
        verify(!button.checked);
        keyClick(Qt.Key_Enter);
        verify(button.checked);
        const held = { key: Qt.Key_Space, isAutoRepeat: true, accepted: false };
        button.handleKey(held);
        verify(held.accepted);
        verify(button.checked, "the repeats of a held key do nothing more");
        verify(findChild(button, "ring").visible, "the keyboard shows the ring");
    }

    function test_the_fill_eases_in_and_out_over_duration_short_and_at_once_under_reduced_motion() {
        Prefs.motion = "on";
        const button = make();
        const fill = findChild(button, "fill");
        button.toggle();
        verify(fill.opacity < 1, "it eases in");
        tryCompare(fill, "opacity", 1, 4 * Tokens.durationShort);
        button.toggle();
        verify(fill.opacity > 0, "and out");
        tryCompare(fill, "opacity", 0, 4 * Tokens.durationShort);
        Prefs.motion = "off";
        button.toggle();
        compare(fill.opacity, 1, "reduced, it is there at once");
    }

    function test_it_is_read_as_a_button_pressed_or_not_and_by_its_word() {
        const button = make();
        compare(button.Accessible.role, Accessible.Button);
        verify(button.Accessible.checkable);
        verify(!button.Accessible.checked);
        compare(button.Accessible.name, "alerts", "on and off are said by the pressed state, not by the name");
        button.toggle();
        verify(button.Accessible.checked);
        button.value = "Home";
        compare(button.Accessible.name, "alerts Home", "a value is read with it");
    }

    function test_its_state_word_says_on_or_off_or_the_value_that_stands_for_it() {
        const button = make({ onWord: "an", offWord: "aus" });
        const state = findChild(button, "state");
        compare(state.text, "aus");
        button.checked = true;
        compare(state.text, "an");
        button.value = "Home";
        compare(state.text, "Home");
        compare(state.font.pixelSize, Tokens.fontSizeXs);
        compare(state.font.weight, Tokens.fontWeightRegular);
        compare(state.lineHeight, Tokens.lineHeightCompact * Tokens.fontSizeXs);
    }

    function test_its_icon_stands_beside_its_word_with_the_state_word_below_from_the_start() {
        for (const density of ["compact", "comfortable"]) {
            Prefs.density = density;
            const button = make();
            const box = findChild(button, "box");
            const glyph = findChild(button, "glyph");
            const word = findChild(button, "word");
            const state = findChild(button, "state");
            const inner = Geometry.buttonBorder + Tokens.controlPadding;
            compare(glyph.x, inner, `${density}: from the start, inside the frame and the padding`);
            compare(glyph.size, Geometry.iconSize);
            compare(word.mapToItem(box, 0, 0).x, inner + Geometry.iconSize + Tokens.spaceS, "the word beside the icon");
            compare(word.font.weight, Tokens.fontWeightSemibold);
            compare(word.font.pixelSize, Tokens.fontSizeS);
            compare(state.mapToItem(box, 0, 0).x, word.mapToItem(box, 0, 0).x);
            compare(state.y, word.y + word.height, "the state word below it");
            compare(box.height, Math.max(Tokens.controlHeight, 2 * Geometry.buttonBorder + word.height + state.height), "no padding above or below the two lines");
            compare(word.mapToItem(box, 0, 0).y - (box.height - word.height - state.height) / 2, 0, "the lines centred");
            compare(button.height, box.height);
        }
    }

    function test_words_too_long_for_its_place_are_cut_at_its_padding() {
        const button = make({ value: "The network of the guest room upstairs, next to the stairs" });
        const state = findChild(button, "state");
        verify(state.truncated);
        compare(state.mapToItem(button, 0, 0).x + state.width, button.width - Geometry.buttonBorder - Tokens.controlPadding);
    }

    function test_disabled_it_keeps_its_state_greys_and_says_why_below() {
        const button = make({ disabledReason: "funk gesperrt" });
        const why = findChild(button, "why");
        verify(why.visible);
        compare(why.text, "funk gesperrt");
        compare(why.y, findChild(button, "box").height + Tokens.spaceXs, "space-xs below it");
        compare(button.height, why.y + why.height);
        compare(button.Accessible.description, "funk gesperrt");
        compare(findChild(button, "frame").border.color.a, 0, "not pressed, no frame");
        compare(findChild(button, "word").color, Tokens.color.disabled);
        button.checked = true;
        compare(findChild(button, "fill").color, Tokens.color.disabled, "pressed, a disabled fill");
        compare(findChild(button, "fill").opacity, 1);
        compare(findChild(button, "word").color, Tokens.color.bg, "with words in the ground colour");
        compare(findChild(button, "frame").border.color, Tokens.color.disabled, "pressed, a disabled frame");
        mousePress(findChild(button, "box"));
        compare(findChild(button, "press").opacity, 0, "no press colour");
        mouseRelease(findChild(button, "box"));
        verify(button.checked, "a press does not switch it");
        button.forceActiveFocus();
        verify(button.activeFocus, "it stays focusable");
        keyClick(Qt.Key_Space);
        verify(button.checked, "nor does a key");
        button.disabledReason = "";
        verify(!why.visible);
    }

    function test_it_has_one_action_so_its_end_switches_like_the_rest_and_a_right_click_or_the_menu_key_does_nothing() {
        const button = make();
        const toggled = spy(button, "toggled");
        compare(findChild(button, "chevron"), null, "no chevron");
        mouseClick(findChild(button, "box"), button.width - 4, button.height / 2);
        verify(button.checked, "the end switches like the rest");
        mouseClick(findChild(button, "box"), 10, 10, Qt.RightButton);
        verify(button.checked, "a right click does not switch it");
        const menu = { key: Qt.Key_Menu, isAutoRepeat: false, accepted: false };
        button.handleKey(menu);
        verify(!menu.accepted, "the menu key is left to others");
        verify(button.checked);
        compare(toggled.count, 1);
    }

    // The buttons follow the one current theme, density and contrast, so the sheet is drawn once per set.
    function test_contact_sheet_of_toggle_buttons_in_both_themes_densities_and_contrasts() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        Tokens.light.accent = inkLight;
        Tokens.light.textOnAccent = textOnInkLight;
        for (const contrast of ["system", "more"]) {
            for (const theme of ["light", "dark"]) {
                saveSheet(theme, "compact", contrast);
                saveSheet(theme, "comfortable", contrast);
            }
        }
    }

    function saveSheet(theme: string, density: string, contrast: string) {
        Prefs.theme = theme;
        Prefs.density = density;
        Prefs.contrast = contrast;
        const sheet = createTemporaryObject(sheetComponent, testCase);
        findChild(sheet, "focused").forceActiveFocus();
        waitForRendering(sheet);
        grabImage(sheet).save(`togglebutton-sheet-${theme}-${density}-${contrast}.png`);
        verify(findChild(sheet, "long").height > 0, `${theme} ${density} ${contrast}`);
        sheet.destroy();
    }
}
