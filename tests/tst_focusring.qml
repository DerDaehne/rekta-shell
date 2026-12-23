pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets

TestCase {
    id: testCase

    name: "FocusRing"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1000
    height: 400

    // The default accent is ink; a test about the accent gives it a colour of its own.
    property color inkLight
    property color inkDark

    Component {
        id: focusable

        Rectangle {
            property alias ring: ring

            width: 120
            height: 80
            activeFocusOnTab: true
            color: Tokens.color.statusErrorTile

            FocusRing {
                id: ring

                onFill: true
            }
        }
    }

    Component {
        id: sheetComponent

        // A ring on every status tile and on both neutral grounds, in both themes.
        Column {
            Repeater {
                model: ["light", "dark"]

                delegate: Rectangle {
                    id: themeBox

                    required property string modelData
                    readonly property var colours: Tokens[modelData]

                    width: row.width + 2 * Tokens.spaceL
                    height: row.height + 2 * Tokens.spaceL
                    color: colours.bg

                    Row {
                        id: row

                        x: Tokens.spaceL
                        y: Tokens.spaceL
                        spacing: Tokens.spaceL

                        Repeater {
                            model: ["Info", "Success", "Warning", "Error", "", "surface"]

                            delegate: Rectangle {
                                id: sample

                                required property string modelData
                                readonly property bool isTile: modelData !== "" && modelData !== "surface"

                                width: 120
                                height: 80
                                radius: Tokens.radiusTile
                                color: isTile ? themeBox.colours[`status${modelData}Tile`] : modelData === "surface" ? themeBox.colours.surface : themeBox.colours.bg

                                Body {
                                    anchors.centerIn: parent
                                    text: sample.isTile ? sample.modelData.toLowerCase() : sample.modelData || "bg"
                                    color: themeBox.colours.textPrimary
                                }

                                FocusRing {
                                    onFill: sample.isTile
                                    ink: themeBox.colours.textPrimary
                                    shown: true
                                    border.color: onFill ? ink : themeBox.colours.focus
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: sceneComponent

        Item {
            property alias first: first
            property alias second: second
            property alias field: field

            width: 600
            height: 300

            Button { id: first; x: 20; y: 20; text: "first" }
            Button { id: second; x: 200; y: 20; text: "second" }
            Field { id: field; x: 20; y: 100; width: 200; label: "field" }
            InputWatch {}
        }
    }

    Component {
        id: windowComponent

        Window {
            property alias scene: loader.item

            width: 600
            height: 300
            visible: true

            Loader {
                id: loader

                sourceComponent: sceneComponent
            }
        }
    }

    Component {
        id: groupsComponent

        Item {
            property alias one: one
            property alias two: two
            property alias other: other
            property alias watch: watch

            width: 600
            height: 300

            Actions {
                y: 20
                width: 600

                Button { id: one; text: "one" }
                Button { id: two; text: "a longer two" }
            }

            Actions {
                y: 200
                width: 600

                Button { id: other; text: "other" }
            }

            InputWatch { id: watch }
        }
    }

    Component {
        id: listComponent

        LongList {
            width: 300
            height: 200
            rows: ["one", "two", "three"].map(text => ({ text, icon: "" }))

            InputWatch {}
        }
    }

    component Stop: Rectangle {
        width: 60
        height: 20
        FocusRing {}
    }

    Component {
        id: thirdComponent

        Button { text: "three" }
    }

    Component {
        id: columnComponent

        Item {
            property alias one: one
            property alias two: two
            property alias watch: watch

            width: 600
            height: 300

            Item {
                readonly property bool ringGroup: true

                Rectangle { id: one; x: 20; y: 20; width: 50; height: 20; FocusRing { objectName: "ring" } }
                Rectangle { id: two; x: 120; y: 90; width: 170; height: 45; FocusRing { objectName: "ring" } }
            }
            InputWatch { id: watch }
        }
    }

    Component {
        id: tippedComponent

        Item {
            readonly property bool overflowTips: true
            property alias away: away
            property alias button: button
            property alias appbarbutton: appbarbutton
            property alias menuitem: menuitem
            property alias select: select

            width: 600
            height: 400

            Item { id: away }
            Button { id: button; text: "one"; tip: "its tip" }
            AppBarButton { id: appbarbutton; y: 300; text: "one"; tip: "its tip" }
            MenuItem { id: menuitem; y: 100; width: 120; text: "a label far too long for its row" }
            Select { id: select; y: 150; width: 120; options: [{ text: "a choice far too long for its box" }]; currentIndex: 0 }
            InputWatch {}
        }
    }

    Component {
        id: menuGroup

        Item {
            property alias one: one
            property alias two: two
            property alias watch: watch

            width: 600
            height: 300
            Menu {
                open: true
                MenuItem { id: one; text: "one" }
                MenuItem { id: two; text: "two" }
            }
            InputWatch { id: watch }
        }
    }

    Component {
        id: tilesGroup

        Item {
            property alias one: one
            property alias two: two
            property alias watch: watch

            width: 600
            height: 300
            TileGrid {
                Tile { id: one }
                Tile { id: two }
            }
            InputWatch { id: watch }
        }
    }

    Component {
        id: facetsGroup

        Item {
            property alias one: one
            property alias two: two
            property alias watch: watch

            width: 600
            height: 300
            Facets {
                width: 600
                height: 300
                Item {
                    Stop { id: one }
                    Stop { id: two; y: 100 }
                }
            }
            InputWatch { id: watch }
        }
    }

    Component {
        id: monthComponent

        Item {
            property alias month: month
            property alias watch: watch

            width: 600
            height: 400
            Month { id: month; today: new Date(2026, 9, 20) }
            InputWatch { id: watch }
        }
    }

    Component {
        id: surfaceComponent

        Window {
            property alias one: one

            width: 600
            height: 300

            Button { id: one; focus: true; text: "one" }
            InputWatch {}
        }
    }

    Component {
        id: forwardingComponent

        Item {
            id: forwarding

            property alias passing: passing
            property var passedOn: []

            width: 600
            height: 300

            Item {
                id: receiver

                Keys.onPressed: event => forwarding.passedOn.push(event.key)
            }
            Item { id: passing; Keys.forwardTo: [receiver] }
            InputWatch {}
        }
    }

    Component {
        id: scopeComponent

        Item {
            property alias away: away
            property alias scope: scope
            property alias inner: inner

            width: 600
            height: 300

            Item { id: away }
            FocusScope {
                id: scope

                Button { id: inner; focus: true; text: "one"; tip: "its tip" }
            }
            InputWatch {}
        }
    }

    function ringOf(control: Item): Item {
        return findChild(control, "ring");
    }

    function init() {
        KeyboardHand.leads = true;
        KeyboardHand.fresh = false;
        KeyboardHand.lastRing = null;
        KeyboardHand.keyed = false;
        Prefs.contrast = "normal";
    }

    function initTestCase() {
        inkLight = Tokens.light.accent;
        inkDark = Tokens.dark.accent;
    }

    function cleanup() {
        Tokens.light.accent = inkLight;
        Tokens.dark.accent = inkDark;
        Prefs.contrast = "system";
    }

    function test_on_a_fill_the_ring_sits_inside_in_the_text_colour() {
        const item = createTemporaryObject(focusable, testCase);
        const ring = item.ring;
        const inset = Geometry.focusRingInsetOnFill - Geometry.focusRingWidth;
        compare(ring.x, inset);
        compare(ring.width, item.width - 2 * inset);
        compare(ring.border.width, Geometry.focusRingWidth);
        compare(ring.border.color, Tokens.color.textPrimary);
    }

    function test_on_a_neutral_ground_the_ring_sits_outside_in_focus() {
        const item = createTemporaryObject(focusable, testCase, { color: Tokens.color.bg });
        item.ring.onFill = false;
        const outset = Geometry.focusRingOffset + Geometry.focusRingWidth;
        compare(item.ring.x, -outset);
        compare(item.ring.width, item.width + 2 * outset);
        compare(item.ring.border.color, Tokens.color.focus);
    }

    function test_on_a_neutral_ground_the_ring_is_the_accent_a_product_sets_too() {
        Tokens.light.accent = "#1f5fd1";
        Tokens.dark.accent = "#1f5fd1";
        const item = createTemporaryObject(focusable, testCase, { color: Tokens.color.bg });
        item.ring.onFill = false;
        compare(item.ring.border.color, Qt.color("#1f5fd1"));
    }

    function test_the_ring_shows_while_its_target_has_focus() {
        const item = createTemporaryObject(focusable, testCase);
        verify(!item.ring.visible);
        item.forceActiveFocus();
        verify(item.ring.visible);
        item.focus = false;
        verify(!item.ring.visible);
    }

    function test_a_press_takes_the_ring_from_the_control_that_wears_it_and_from_every_other() {
        const scene = createTemporaryObject(sceneComponent, testCase);
        scene.first.forceActiveFocus();
        keyClick(Qt.Key_Tab);
        verify(ringOf(scene.second).visible, "the keys before the press led there");
        mouseClick(scene.second);
        verify(!ringOf(scene.second).visible, "pressed itself");
        scene.first.forceActiveFocus();
        verify(!ringOf(scene.first).visible, "focus the program moves after the press");
    }

    function test_a_finger_takes_the_ring_as_a_pointer_does() {
        const scene = createTemporaryObject(sceneComponent, testCase);
        scene.first.forceActiveFocus();
        verify(ringOf(scene.first).visible);
        const finger = touchEvent(scene.second);
        finger.press(0, scene.second, 5, 5).commit();
        verify(!ringOf(scene.first).visible, "as soon as it is down");
        finger.release(0, scene.second, 5, 5).commit();
    }

    function test_the_first_key_that_moves_the_focus_brings_the_ring_back() {
        const scene = createTemporaryObject(sceneComponent, testCase);
        scene.first.forceActiveFocus();
        mouseClick(scene.second);
        keyClick(Qt.Key_Shift);
        scene.second.forceActiveFocus();
        verify(!ringOf(scene.second).visible, "a bare Shift moves nothing");
        scene.first.forceActiveFocus();
        keyClick(Qt.Key_Tab);
        verify(scene.second.activeFocus);
        verify(ringOf(scene.second).visible);
    }

    function test_a_key_the_program_answers_by_moving_the_focus_brings_the_ring() {
        const scene = createTemporaryObject(sceneComponent, testCase);
        scene.first.clicked.connect(() => scene.second.forceActiveFocus());
        scene.first.forceActiveFocus();
        mouseClick(scene, 1, 1);
        keyPress(Qt.Key_Return);
        verify(ringOf(scene.second).visible);
        keyRelease(Qt.Key_Return);
    }

    function test_a_window_that_gives_the_focus_back_after_a_press_shows_no_ring_for_any_moment() {
        const window = createTemporaryObject(windowComponent, testCase);
        const scene = window.scene;
        window.requestActivate();
        tryVerify(() => window.active);
        scene.first.forceActiveFocus();
        tryVerify(() => scene.first.activeFocus);
        mouseClick(scene.first);
        // A letter typed there: it moved nothing, so the ring stays away.
        KeyboardHand.hear(Qt.Key_A);
        const rings = [];
        ringOf(scene.first).visibleChanged.connect(() => rings.push(ringOf(scene.first).visible));
        testCase.Window.window.requestActivate();
        tryVerify(() => !scene.first.activeFocus, 5000, "the window lost the keyboard");
        window.requestActivate();
        tryVerify(() => scene.first.activeFocus, 5000, "and got it back");
        compare(rings.length, 0);
    }

    function test_a_field_with_a_caret_keeps_its_ring_after_a_click_and_a_read_only_one_does_not() {
        const scene = createTemporaryObject(sceneComponent, testCase);
        const input = findChild(scene.field, "input");
        mouseClick(input);
        verify(input.activeFocus);
        verify(ringOf(scene.field).visible, "the next key goes there");
        scene.field.readOnly = true;
        verify(!ringOf(scene.field).visible);
    }

    function test_the_entry_of_a_list_wears_the_ring_after_a_press_only_under_more_contrast() {
        const list = createTemporaryObject(listComponent, testCase);
        mouseClick(list, 20, Tokens.controlHeight * 1.5);
        list.forceActiveFocus();
        const row = list.scroller.itemAtIndex(1);
        verify(!ringOf(row).visible);
        Prefs.contrast = "more";
        verify(ringOf(row).visible, "beside its fill");
        Prefs.contrast = "normal";
        keyClick(Qt.Key_Down);
        verify(ringOf(list.scroller.itemAtIndex(2)).visible, "a key led there");
    }

    function test_a_key_only_the_compositor_hears_brings_the_ring_and_so_does_a_finger_take_it() {
        const scene = createTemporaryObject(sceneComponent, testCase);
        mouseClick(scene, 1, 1);
        KeyboardHand.led();
        scene.first.forceActiveFocus();
        verify(ringOf(scene.first).visible);
        KeyboardHand.pressed();
        verify(!ringOf(scene.first).visible);
    }

    function traveller(scene: var): var {
        return findChild(scene.watch, "traveller");
    }

    function test_within_a_group_the_ring_travels_to_the_next_control_over_duration_press_and_the_focus_is_there_at_once() {
        const scene = createTemporaryObject(groupsComponent, testCase);
        scene.one.forceActiveFocus();
        const start = ringOf(scene.one).mapToItem(scene, 0, 0);
        const end = ringOf(scene.two).mapToItem(scene, 0, 0);
        const seen = [];
        traveller(scene).xChanged.connect(() => seen.push(traveller(scene).x));
        keyPress(Qt.Key_Tab);
        verify(scene.two.activeFocus);
        verify(traveller(scene).visible);
        compare(ringOf(scene.two).opacity, 0, "one ring, not two");
        keyRelease(Qt.Key_Tab);
        tryVerify(() => !traveller(scene).visible, 1000);
        compare(ringOf(scene.two).opacity, 1, "it has landed");
        verify(seen.some(x => x > start.x + 1 && x < end.x - 1), `on its way: ${seen}`);
        fuzzyCompare(seen[seen.length - 1], end.x, 0.01);
    }

    function test_enter_acts_on_the_new_control_while_its_ring_is_still_on_its_way() {
        const scene = createTemporaryObject(groupsComponent, testCase);
        const clicks = [];
        scene.two.clicked.connect(() => clicks.push("two"));
        scene.one.forceActiveFocus();
        keyPress(Qt.Key_Tab);
        verify(traveller(scene).visible);
        keyClick(Qt.Key_Return);
        compare(clicks, ["two"]);
        keyRelease(Qt.Key_Tab);
    }

    function test_the_ring_jumps_between_groups_on_a_held_key_and_under_reduced_motion() {
        const scene = createTemporaryObject(groupsComponent, testCase);
        scene.two.forceActiveFocus();
        keyClick(Qt.Key_Tab);
        verify(scene.other.activeFocus);
        verify(!traveller(scene).visible, "between groups");
        scene.one.forceActiveFocus();
        KeyboardHand.fresh = false;
        scene.two.forceActiveFocus();
        verify(!traveller(scene).visible, "a key held or none");
        scene.one.forceActiveFocus();
        Prefs.motion = "off";
        keyClick(Qt.Key_Tab);
        verify(scene.two.activeFocus && !traveller(scene).visible, "reduced motion");
        compare(ringOf(scene.two).opacity, 1);
        Prefs.motion = "system";
    }

    function test_a_press_ends_the_way_of_a_ring_at_once() {
        const scene = createTemporaryObject(groupsComponent, testCase);
        scene.one.forceActiveFocus();
        keyPress(Qt.Key_Tab);
        verify(traveller(scene).visible);
        mousePress(scene, 590, 290);
        verify(!traveller(scene).visible);
        mouseRelease(scene, 590, 290);
        keyRelease(Qt.Key_Tab);
    }

    function test_an_arrow_in_a_long_list_moves_the_ring_of_its_rows_and_not_that_of_the_list() {
        const list = createTemporaryObject(listComponent, testCase);
        list.forceActiveFocus();
        const watch = Array.from(list.children).find(child => child instanceof InputWatch);
        let ways = 0;
        KeyboardHand.travels.connect(() => ways++);
        KeyboardHand.fresh = true;
        list.focus = false;
        list.forceActiveFocus();
        compare(ways, 0, "coming in, the ring of the list and that of its row are simply there");
        keyPress(Qt.Key_Down);
        compare(list.active, 1);
        const travelling = findChild(watch, "traveller");
        verify(travelling.visible);
        compare(travelling.to, ringOf(list.scroller.itemAtIndex(1)));
        keyRelease(Qt.Key_Down);
        tryVerify(() => !travelling.visible, 1000);
    }

    function test_a_second_key_takes_the_ring_on_from_where_it_is_and_not_from_the_control_between() {
        const scene = createTemporaryObject(groupsComponent, testCase);
        const third = createTemporaryObject(thirdComponent, scene.one.parent);
        const way = traveller(scene);
        scene.one.forceActiveFocus();
        keyClick(Qt.Key_Tab);
        tryVerify(() => way.way > 0.2, 500, "under way", 1);
        const between = ringOf(scene.two).mapToItem(scene, 0, 0).x;
        const seen = way.x;
        verify(seen < between - 2, "premise: not there yet");
        keyPress(Qt.Key_Tab);
        verify(third.activeFocus);
        const run = Array.from(way.data).find(child => child instanceof NumberAnimation);
        run.pause();
        way.way = 1;
        way.way = 0;
        fuzzyCompare(way.x, seen, 0.01, "it turns to the next control from where it is");
        run.resume();
        keyRelease(Qt.Key_Tab);
        tryCompare(ringOf(third), "opacity", 1);
    }

    function test_the_way_takes_duration_press_and_both_axes_and_sizes_go_with_it() {
        const scene = createTemporaryObject(columnComponent, testCase);
        const way = traveller(scene);
        scene.one.forceActiveFocus();
        const a = ringOf(scene.one).mapToItem(scene, 0, 0, ringOf(scene.one).width, ringOf(scene.one).height);
        const b = ringOf(scene.two).mapToItem(scene, 0, 0, ringOf(scene.two).width, ringOf(scene.two).height);
        KeyboardHand.fresh = true;
        scene.two.forceActiveFocus();
        const run = Array.from(way.data).find(child => child instanceof NumberAnimation);
        compare(run.duration, 100);
        run.pause();
        way.way = 0.5;
        for (const [now, from, to] of [[way.x, a.x, b.x], [way.y, a.y, b.y], [way.width, a.width, b.width], [way.height, a.height, b.height]]) {
            verify(Math.abs(to - from) > 2, "premise: the two ends differ");
            fuzzyCompare(now, (from + to) / 2, 0.01);
        }
    }

    function test_only_the_window_of_the_control_draws_the_way() {
        const other = createTemporaryObject(windowComponent, testCase);
        const scene = createTemporaryObject(groupsComponent, testCase);
        KeyboardHand.fresh = true;
        scene.one.forceActiveFocus();
        scene.two.forceActiveFocus();
        verify(traveller(scene).visible);
        const watch = Array.from(other.scene.children).find(child => child instanceof InputWatch);
        compare(findChild(watch, "traveller").to, null);
    }

    function test_once_the_key_is_up_a_focus_the_program_moves_makes_no_way() {
        const scene = createTemporaryObject(groupsComponent, testCase);
        scene.one.forceActiveFocus();
        keyClick(Qt.Key_A);
        scene.two.forceActiveFocus();
        verify(ringOf(scene.two).visible);
        verify(!traveller(scene).visible);
    }

    function test_any_button_of_a_mouse_takes_the_ring_data() {
        return [{ tag: "right", button: Qt.RightButton }, { tag: "middle", button: Qt.MiddleButton }];
    }

    function test_any_button_of_a_mouse_takes_the_ring(data) {
        const scene = createTemporaryObject(sceneComponent, testCase);
        scene.first.forceActiveFocus();
        verify(ringOf(scene.first).visible);
        mousePress(scene, 1, 1, data.button);
        verify(!ringOf(scene.first).visible);
        mouseRelease(scene, 1, 1, data.button);
    }

    function test_a_key_that_moves_brings_the_ring_and_a_bare_one_or_a_letter_does_not_data() {
        const moving = ["Tab", "Backtab", "Up", "Down", "Left", "Right", "Home", "End", "PageUp", "PageDown"];
        const other = ["Shift", "Control", "Alt", "AltGr", "Meta", "CapsLock"];
        return moving.map(key => ({ tag: key, brings: true, keyed: true })).concat(other.map(key => ({ tag: key, brings: false, keyed: false })), [{ tag: "A", brings: false, keyed: true }]);
    }

    function test_a_key_that_moves_brings_the_ring_and_a_bare_one_or_a_letter_does_not(data) {
        KeyboardHand.pressed();
        KeyboardHand.hear(Qt[`Key_${data.tag}`]);
        compare(KeyboardHand.leads, data.brings);
        compare(KeyboardHand.keyed, data.keyed);
    }

    function test_a_window_that_comes_back_after_a_press_and_a_letter_shows_no_tip_either() {
        const window = createTemporaryObject(windowComponent, testCase);
        const first = window.scene.first;
        first.tip = "its tip";
        window.requestActivate();
        tryVerify(() => window.active);
        first.forceActiveFocus();
        tryVerify(() => first.activeFocus);
        mouseClick(first);
        KeyboardHand.hear(Qt.Key_A);
        testCase.Window.window.requestActivate();
        tryVerify(() => !first.activeFocus);
        window.requestActivate();
        tryVerify(() => first.activeFocus);
        verify(!ringOf(first).visible);
        compare(Tips.target, null, "no ring, so no tip");
    }

    function test_a_key_the_program_answers_by_moving_the_focus_brings_the_tip_with_the_ring() {
        const scene = createTemporaryObject(sceneComponent, testCase);
        scene.second.tip = "its tip";
        scene.first.clicked.connect(() => scene.second.forceActiveFocus());
        scene.first.forceActiveFocus();
        mouseClick(scene, 1, 1);
        keyClick(Qt.Key_Return);
        verify(ringOf(scene.second).visible);
        compare(Tips.text, "its tip");
        verify(Tips.target !== null);
        Tips.hide();
    }

    function test_focus_the_program_gives_after_a_press_shows_no_tip_and_after_a_key_it_does_data() {
        return ["button", "appbarbutton", "menuitem", "select"].map(name => ({ tag: name }));
    }

    function test_focus_the_program_gives_after_a_press_shows_no_tip_and_after_a_key_it_does(data) {
        const scene = createTemporaryObject(tippedComponent, testCase);
        const control = scene[data.tag];
        KeyboardHand.pressed();
        control.forceActiveFocus();
        verify(control.activeFocus);
        compare(Tips.target, null, "after a press");
        scene.away.forceActiveFocus();
        KeyboardHand.led();
        control.forceActiveFocus();
        verify(Tips.target !== null, "after a key");
        Tips.hide();
    }

    function test_only_a_menu_and_a_grid_of_tiles_are_groups_the_facets_of_a_panel_are_none_data() {
        return [
            { tag: "menu", make: menuGroup, group: true },
            { tag: "tiles", make: tilesGroup, group: true },
            { tag: "facets", make: facetsGroup, group: false }
        ];
    }

    function test_only_a_menu_and_a_grid_of_tiles_are_groups_the_facets_of_a_panel_are_none(data) {
        const scene = createTemporaryObject(data.make, testCase);
        KeyboardHand.fresh = true;
        scene.one.forceActiveFocus();
        scene.two.forceActiveFocus();
        verify(scene.two.activeFocus);
        compare(traveller(scene).visible, data.group);
    }

    function test_an_arrow_in_a_month_moves_the_ring_to_the_next_day_in_view() {
        const scene = createTemporaryObject(monthComponent, testCase);
        scene.month.forceActiveFocus();
        keyPress(Qt.Key_Right);
        verify(traveller(scene).visible);
        keyRelease(Qt.Key_Right);
    }

    function test_a_ring_turned_in_one_group_and_gone_to_another_starts_there_from_its_own_control() {
        const scene = createTemporaryObject(groupsComponent, testCase);
        const more = createTemporaryObject(thirdComponent, scene.other.parent);
        const way = traveller(scene);
        KeyboardHand.fresh = true;
        scene.one.forceActiveFocus();
        scene.two.forceActiveFocus();
        verify(way.visible, "premise: under way in the first group");
        scene.other.forceActiveFocus();
        more.forceActiveFocus();
        compare(way.from, ringOf(scene.other));
        compare(way.turned, null);
    }

    function test_a_ring_sets_out_only_from_the_control_the_focus_leaves_data() {
        return [{ tag: "through one without a ring" }, { tag: "after a press", pressed: true }];
    }

    function test_a_ring_sets_out_only_from_the_control_the_focus_leaves(data) {
        const scene = createTemporaryObject(groupsComponent, testCase);
        KeyboardHand.fresh = true;
        scene.one.forceActiveFocus();
        verify(ringOf(scene.one).visible);
        if (data.pressed)
            KeyboardHand.pressed();
        scene.forceActiveFocus();
        KeyboardHand.hear(Qt.Key_A);
        scene.two.forceActiveFocus();
        verify(ringOf(scene.two).visible);
        verify(!traveller(scene).visible);
    }

    // The press left the control without a ring, and the key that moves on shows it none before it goes.
    function test_the_first_key_after_a_press_has_the_ring_at_its_target_at_once_and_from_a_field_with_a_caret_it_travels_data() {
        return [
            { tag: "a key that moves", key: Qt.Key_Down },
            { tag: "a key the program answers", key: Qt.Key_A },
            { tag: "from a field that kept its ring", key: Qt.Key_Down, caret: true }
        ];
    }

    function test_the_first_key_after_a_press_has_the_ring_at_its_target_at_once_and_from_a_field_with_a_caret_it_travels(data) {
        const scene = createTemporaryObject(groupsComponent, testCase);
        (ringOf(scene.one) as FocusRing).caret = data.caret === true;
        KeyboardHand.pressed();
        scene.one.forceActiveFocus();
        KeyboardHand.fresh = true;
        KeyboardHand.hear(data.key);
        scene.two.forceActiveFocus();
        verify(ringOf(scene.two).visible);
        compare(traveller(scene).visible, data.caret === true);
        compare(ringOf(scene.two).opacity, data.caret === true ? 0 : 1);
    }

    function test_a_control_a_turned_ring_was_on_its_way_to_wears_its_ring_when_the_focus_comes_back() {
        const scene = createTemporaryObject(groupsComponent, testCase);
        const third = createTemporaryObject(thirdComponent, scene.one.parent);
        KeyboardHand.fresh = true;
        scene.one.forceActiveFocus();
        scene.two.forceActiveFocus();
        third.forceActiveFocus();
        compare(traveller(scene).to, ringOf(third), "premise: it was turned on its way to two");
        KeyboardHand.fresh = false;
        scene.two.forceActiveFocus();
        verify(ringOf(scene.two).visible);
        compare(ringOf(scene.two).opacity, 1);
    }

    function test_an_item_that_passes_its_keys_on_still_does_so_once_the_watch_hears_them() {
        const scene = createTemporaryObject(forwardingComponent, testCase);
        scene.passing.forceActiveFocus();
        KeyboardHand.pressed();
        keyClick(Qt.Key_Down);
        compare(scene.passedOn, [Qt.Key_Down]);
        verify(KeyboardHand.leads, "and the watch hears it too");
    }

    function test_focus_that_comes_into_a_scope_brings_the_tip_only_with_the_ring_data() {
        return [{ tag: "a press alone", key: false }, { tag: "a letter the program answers", key: true }];
    }

    function test_focus_that_comes_into_a_scope_brings_the_tip_only_with_the_ring(data) {
        const scene = createTemporaryObject(scopeComponent, testCase);
        scene.away.forceActiveFocus();
        KeyboardHand.pressed();
        if (data.key)
            KeyboardHand.hear(Qt.Key_A);
        scene.scope.forceActiveFocus();
        verify(scene.inner.activeFocus);
        compare(ringOf(scene.inner).visible, data.key);
        compare(Tips.target !== null, data.key);
        Tips.hide();
    }

    function test_a_surface_a_key_opens_again_after_a_press_wears_the_ring_as_the_first_time() {
        const surface = createTemporaryObject(surfaceComponent, testCase);
        for (const time of ["first", "second"]) {
            KeyboardHand.pressed();
            KeyboardHand.hear(Qt.Key_Question);
            surface.show();
            surface.requestActivate();
            surface.one.forceActiveFocus();
            tryVerify(() => surface.one.activeFocus);
            verify(ringOf(surface.one).visible, time);
            testCase.Window.window.requestActivate();
            tryVerify(() => !surface.one.activeFocus);
            surface.hide();
            tryVerify(() => !surface.visible);
        }
    }

    function test_contact_sheet_of_rings_on_every_status_fill_and_neutral_ground() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        const sheet = createTemporaryObject(sheetComponent, testCase);
        waitForRendering(sheet);
        grabImage(sheet).save("focus-ring-sheet.png");
        verify(sheet.width > 0 && sheet.height > 0);
    }
}
