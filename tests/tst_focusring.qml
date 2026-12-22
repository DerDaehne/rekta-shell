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
        id: listComponent

        LongList {
            width: 300
            height: 200
            rows: ["one", "two", "three"].map(text => ({ text, icon: "" }))

            InputWatch {}
        }
    }

    function ringOf(control: Item): Item {
        return findChild(control, "ring");
    }

    function init() {
        KeyboardHand.leads = true;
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

    function test_contact_sheet_of_rings_on_every_status_fill_and_neutral_ground() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        const sheet = createTemporaryObject(sheetComponent, testCase);
        waitForRendering(sheet);
        grabImage(sheet).save("focus-ring-sheet.png");
        verify(sheet.width > 0 && sheet.height > 0);
    }
}
