pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets

TestCase {
    id: testCase

    name: "ThinScrollbar"
    visible: true
    when: windowShown
    width: 1000
    height: 500

    readonly property real boxHeight: 400
    readonly property real bodyWidth: 300

    // The section the panorama gives its width and its height, as in the Start.
    Component {
        id: hostComponent

        Panorama {
            width: 900
            height: testCase.boxHeight
            placeWidth: 900
            viewportHeight: 800
        }
    }

    Component {
        id: sectionComponent

        Section {
            id: section

            property real tall: 1200

            sectionWidth: testCase.bodyWidth

            Item {
                objectName: "content"
                width: parent.width
                height: section.tall
            }
        }
    }

    // A row as wide as the section, with its focus ring on.
    Component {
        id: rowSectionComponent

        Section {
            id: section

            property real tall: 1200

            sectionWidth: testCase.bodyWidth

            Item {
                objectName: "row"
                width: parent.width
                height: 40

                FocusRing {
                    shown: true
                }
            }

            Item {
                width: parent.width
                height: section.tall
            }
        }
    }

    // The panorama the last section of sectionFrom stands in.
    property var lastHost
    property color lowAtStart
    property color mediumAtStart

    function initTestCase() {
        lowAtStart = Tokens.light.textContrastLow;
        mediumAtStart = Tokens.light.textContrastMedium;
    }

    Component {
        id: panoramaComponent

        Panorama {
            width: 900
            height: testCase.boxHeight
            placeWidth: 900
            viewportHeight: 800

            Section {
                objectName: "only"

                Item {
                    width: parent.width
                    height: 1200
                }
            }
        }
    }

    function cleanup() {
        Prefs.theme = "system";
        Tokens.light.textContrastLow = lowAtStart;
        Tokens.light.textContrastMedium = mediumAtStart;
    }

    function sectionOf(tall: real): var {
        return sectionFrom(sectionComponent, tall, {});
    }

    function sectionIn(host: var, properties: var): var {
        return sectionComponent.createObject(host.sectionParent, properties);
    }

    function sectionFrom(component: Component, tall: real, properties: var): var {
        const host = createTemporaryObject(hostComponent, testCase);
        lastHost = host;
        const section = component.createObject(host.sectionParent, Object.assign({
            tall: tall
        }, properties));
        settle(section);
        return section;
    }

    // The content lays out on the frame after the section is made, and the panorama widens the section after that.
    function settle(section: var) {
        tryVerify(() => section.height === testCase.boxHeight && section.contentHeight >= section.tall);
        const overflows = section.contentHeight - testCase.boxHeight > 1;
        tryCompare(section, "gutter", overflows ? Geometry.scrollbarGutter : 0);
        tryCompare(section, "width", testCase.bodyWidth + section.gutter);
    }

    function barOf(section: var): var {
        return findChild(section, "scrollbar");
    }

    function gripOf(section: var): var {
        return findChild(barOf(section), "grip");
    }

    function test_a_section_that_fits_shows_no_grip() {
        const section = sectionOf(100);
        compare(barOf(section).overflowing, false);
        compare(gripOf(section), null);
    }

    function test_a_section_that_overflows_shows_a_grip() {
        const section = sectionOf(1200);
        verify(gripOf(section) !== null);
        verify(gripOf(section).visible);
    }

    function test_a_stacked_section_shows_no_bar() {
        const section = sectionOf(1200);
        section.stacked = true;
        compare(barOf(section).visible, false);
        compare(section.gutter, 0);
    }

    function test_the_grip_is_rektas_thickness_square_and_stands_in_its_gutter_inset_from_the_trailing_edge() {
        const section = sectionOf(1200);
        const grip = gripOf(section);
        compare(grip.width, Tokens.scrollbarThickness);
        compare(grip.radius, 0);
        compare(grip.mapToItem(section, 0, 0).x + grip.width, section.width - Geometry.scrollbarInset);
        compare(barOf(section).mapToItem(section, 0, 0).x + barOf(section).width, section.width);
        compare(barOf(section).width, Geometry.scrollbarGutter);
    }

    function test_rektas_gutter_is_ten_pixels_with_the_grip_inset_two() {
        compare(Geometry.scrollbarGutter, 10);
        compare(Geometry.scrollbarInset, 2);
    }

    function test_the_grip_is_as_long_as_the_share_of_the_content_that_shows() {
        const section = sectionOf(1200);
        compare(gripOf(section).height, testCase.boxHeight * testCase.boxHeight / section.contentHeight);
    }

    function test_the_grip_is_never_shorter_than_rektas_minimum_however_long_the_content() {
        const section = sectionOf(400000);
        compare(gripOf(section).height, Tokens.scrollbarGripMin);
    }

    function test_the_grip_is_never_longer_than_the_box() {
        const section = sectionOf(testCase.boxHeight + 2 * Tokens.spaceXl + 5);
        verify(gripOf(section).height <= testCase.boxHeight);
        verify(gripOf(section).height >= Tokens.scrollbarGripMin);
    }

    function test_one_pixel_of_overflow_shows_no_grip_and_two_show_one() {
        const fits = sectionOf(testCase.boxHeight - 2 * Tokens.spaceXl + 1);
        compare(fits.contentHeight - testCase.boxHeight, 1);
        compare(gripOf(fits), null);
        compare(fits.gutter, 0);
        const overflows = sectionOf(testCase.boxHeight - 2 * Tokens.spaceXl + 2);
        verify(gripOf(overflows) !== null);
        compare(overflows.gutter, Geometry.scrollbarGutter);
    }

    function test_the_grip_stays_in_the_box_while_the_content_is_pulled_past_its_ends() {
        const section = sectionOf(1200);
        const grip = gripOf(section);
        section.scroller.contentY = section.contentHeight - testCase.boxHeight + 80;
        compare(grip.y + grip.height, testCase.boxHeight);
        section.scroller.contentY = -80;
        compare(grip.y, 0);
    }

    function test_the_grip_follows_the_scroll_from_the_top_to_the_bottom_edge() {
        const section = sectionOf(1200);
        const grip = gripOf(section);
        compare(grip.y, 0);
        section.scroller.contentY = section.contentHeight - testCase.boxHeight;
        compare(grip.y + grip.height, testCase.boxHeight);
        section.scroller.contentY = (section.contentHeight - testCase.boxHeight) / 2;
        compare(grip.y, (testCase.boxHeight - grip.height) / 2);
    }

    function test_the_grip_rests_in_text_contrast_low_and_turns_medium_under_the_pointer() {
        Prefs.theme = "light";
        Tokens.light.textContrastLow = "#112233";
        Tokens.light.textContrastMedium = "#445566";
        const section = sectionOf(1200);
        const grip = gripOf(section);
        compare(grip.color, Qt.color("#112233"));
        mouseMove(barOf(section), barOf(section).width / 2, grip.height / 2);
        tryCompare(grip, "color", Qt.color("#445566"));
        mouseMove(testCase, 600, 450);
        tryCompare(grip, "color", Qt.color("#112233"));
    }

    function test_the_grip_lights_exactly_where_it_is_drawn_and_not_beside_it() {
        Prefs.theme = "light";
        Tokens.light.textContrastLow = "#112233";
        Tokens.light.textContrastMedium = "#445566";
        const section = sectionOf(1200);
        const grip = gripOf(section);
        const bar = barOf(section);
        const left = Geometry.scrollbarGutter - Geometry.scrollbarInset - Tokens.scrollbarThickness;
        mouseMove(bar, left + 1, 20);
        tryCompare(grip, "color", Qt.color("#445566"));
        mouseMove(bar, left - 1, 20);
        tryCompare(grip, "color", Qt.color("#112233"));
        mouseMove(bar, Geometry.scrollbarGutter - Geometry.scrollbarInset + 1, 20);
        tryCompare(grip, "color", Qt.color("#112233"));
        mouseMove(testCase, 600, 450);
    }

    function test_the_grip_stays_medium_while_dragged_even_when_the_pointer_leaves_it() {
        Prefs.theme = "light";
        Tokens.light.textContrastLow = "#112233";
        Tokens.light.textContrastMedium = "#445566";
        const section = sectionOf(1200);
        const grip = gripOf(section);
        const bar = barOf(section);
        mousePress(bar, bar.width / 2, 5);
        mouseMove(bar, bar.width / 2, 200);
        mouseMove(bar, bar.width / 2 - 100, 200);
        compare(grip.color, Qt.color("#445566"));
        mouseRelease(bar, bar.width / 2 - 100, 200);
    }

    function test_dragging_the_grip_scrolls_the_content_in_proportion() {
        const section = sectionOf(1200);
        const grip = gripOf(section);
        const bar = barOf(section);
        const travel = testCase.boxHeight - grip.height;
        const most = section.contentHeight - testCase.boxHeight;
        mousePress(bar, bar.width / 2, 5);
        mouseMove(bar, bar.width / 2, 5 + travel / 2);
        mouseRelease(bar, bar.width / 2, 5 + travel / 2);
        fuzzyCompare(section.contentY, most / 2, 1);
    }

    function test_dragging_past_the_ends_stops_at_the_ends() {
        const section = sectionOf(1200);
        const bar = barOf(section);
        mousePress(bar, bar.width / 2, 5);
        mouseMove(bar, bar.width / 2, 5 + 2000);
        compare(section.contentY, section.contentHeight - testCase.boxHeight);
        mouseMove(bar, bar.width / 2, 5 - 2000);
        compare(section.contentY, 0);
        mouseRelease(bar, bar.width / 2, 5 - 2000);
    }

    function test_a_press_beside_the_grip_scrolls_nothing_as_rekta_has_no_track() {
        const section = sectionOf(1200);
        const bar = barOf(section);
        mouseClick(bar, bar.width / 2, testCase.boxHeight - 5);
        compare(section.contentY, 0);
    }

    Component {
        id: threeSectionsComponent

        Panorama {
            width: 900
            height: testCase.boxHeight
            placeWidth: 900
            viewportHeight: 800

            Section {
                objectName: "first"

                Item {
                    width: parent.width
                    height: 1200
                }
            }

            Section {
                Item {
                    width: parent.width
                    height: 1200
                }
            }

            Section {
                Item {
                    width: parent.width
                    height: 1200
                }
            }
        }
    }

    function firstGripIn(panorama: var): var {
        const section = findChild(panorama, "first");
        tryVerify(() => section.height > 0 && findChild(section, "grip") !== null);
        return findChild(section, "grip");
    }

    function panoramaFlick(panorama: var): var {
        return panorama.children.find(child => child instanceof Flickable);
    }

    function swipe(from: point, to: point) {
        const finger = touchEvent(testCase);
        finger.press(0, testCase, from.x, from.y).commit();
        wait(16);
        for (let step = 1; step <= 10; step++) {
            finger.move(0, testCase, from.x + (to.x - from.x) * step / 10, from.y + (to.y - from.y) * step / 10).commit();
            wait(16);
        }
        finger.release(0, testCase, to.x, to.y).commit();
    }

    function test_a_finger_drawn_down_the_grip_scrolls_the_section_in_proportion() {
        const panorama = createTemporaryObject(threeSectionsComponent, testCase);
        const grip = firstGripIn(panorama);
        const section = findChild(panorama, "first");
        const at = grip.mapToItem(testCase, grip.width / 2, 20);
        const travel = section.height - grip.height;
        const range = section.contentHeight - section.height;
        swipe(at, Qt.point(at.x, at.y + 100));
        fuzzyCompare(section.contentY, 100 * range / travel, 2);
    }

    function test_a_finger_swiped_sideways_from_the_grip_moves_no_panorama() {
        const panorama = createTemporaryObject(threeSectionsComponent, testCase);
        const grip = firstGripIn(panorama);
        const at = grip.mapToItem(testCase, grip.width / 2, grip.height / 2);
        swipe(at, Qt.point(at.x - 300, at.y));
        compare(panoramaFlick(panorama).contentX, 0);
    }

    function test_a_finger_swiped_sideways_beside_the_grip_does_move_the_panorama() {
        const panorama = createTemporaryObject(threeSectionsComponent, testCase);
        const grip = firstGripIn(panorama);
        const at = grip.mapToItem(testCase, grip.width / 2, grip.height + 40);
        swipe(at, Qt.point(at.x - 300, at.y));
        tryVerify(() => panoramaFlick(panorama).contentX > 0);
    }

    function test_a_press_in_the_empty_track_and_a_drag_scroll_nothing_as_rekta_has_no_track() {
        const panorama = createTemporaryObject(threeSectionsComponent, testCase);
        const grip = firstGripIn(panorama);
        const section = findChild(panorama, "first");
        const below = grip.mapToItem(testCase, grip.width / 2, grip.height + 20);
        mousePress(testCase, below.x, below.y);
        mouseMove(testCase, below.x, below.y + 60);
        mouseRelease(testCase, below.x, below.y + 60);
        compare(section.contentY, 0);
    }

    function test_a_press_on_the_grip_stops_a_flick_that_is_running() {
        const panorama = createTemporaryObject(threeSectionsComponent, testCase);
        const grip = firstGripIn(panorama);
        const section = findChild(panorama, "first");
        section.scroller.flick(0, -4000);
        verify(section.scroller.flicking);
        const at = grip.mapToItem(testCase, grip.width / 2, grip.height / 2);
        mousePress(testCase, at.x, at.y);
        verify(!section.scroller.flicking);
        mouseRelease(testCase, at.x, at.y);
    }

    function test_a_section_is_wider_by_the_gutter_while_it_overflows_and_its_content_is_not() {
        const fits = sectionOf(100);
        const overflows = sectionOf(1200);
        compare(fits.width, testCase.bodyWidth);
        compare(overflows.width, testCase.bodyWidth + 10);
        compare(findChild(overflows, "content").width, findChild(fits, "content").width);
        compare(findChild(fits, "content").width, testCase.bodyWidth - Tokens.spaceS);
        compare(overflows.contentItem.width, fits.contentItem.width + 10);
    }

    function test_a_panorama_made_lower_gives_a_section_its_gutter_and_made_higher_takes_it_away() {
        const section = sectionOf(100);
        compare(section.gutter, 0);
        lastHost.height = section.contentHeight - 50;
        tryCompare(section, "gutter", Geometry.scrollbarGutter);
        tryCompare(section, "width", testCase.bodyWidth + Geometry.scrollbarGutter);
        verify(gripOf(section) !== null);
        lastHost.height = testCase.boxHeight;
        tryCompare(section, "gutter", 0);
        tryCompare(section, "width", testCase.bodyWidth);
    }

    function test_a_section_that_stops_overflowing_loses_its_grip_and_its_gutter() {
        const section = sectionOf(1200);
        verify(gripOf(section) !== null);
        compare(section.width, testCase.bodyWidth + 10);
        section.tall = 100;
        tryVerify(() => gripOf(section) === null);
        tryCompare(section, "width", testCase.bodyWidth);
        compare(findChild(section, "content").width, testCase.bodyWidth - Tokens.spaceS);
    }

    function test_the_sections_after_an_overflowing_one_stand_further_by_the_gutter_only_while_it_overflows() {
        const host = createTemporaryObject(hostComponent, testCase);
        const first = sectionIn(host, {
            tall: 1200
        });
        const second = sectionIn(host, {
            tall: 100
        });
        settle(first);
        settle(second);
        compare(host.gap, Tokens.spaceXl);
        compare(second.x - first.x, testCase.bodyWidth + 10 + Tokens.spaceXl);
        first.tall = 100;
        tryCompare(second, "x", first.x + testCase.bodyWidth + Tokens.spaceXl);
    }

    function test_a_section_whose_height_flips_the_overflow_settles_with_one_width_and_no_feedback() {
        const section = sectionOf(testCase.boxHeight - 2 * Tokens.spaceXl + 2);
        const widths = [];
        section.widthChanged.connect(() => widths.push(section.width));
        waitForRendering(section);
        wait(100);
        compare(widths.length, 0, "a width that settled stays");
        compare(section.width, testCase.bodyWidth + 10);
        section.tall -= 1;
        tryCompare(section, "width", testCase.bodyWidth);
        wait(100);
        compare(widths, [testCase.bodyWidth], "one change, no back and forth");
    }

    function test_the_grip_clears_the_content_by_the_rest_of_the_padding_and_the_inset() {
        const section = sectionOf(1200);
        const content = findChild(section, "content");
        const contentEdge = content.mapToItem(section, content.width, 0).x;
        const gripEdge = gripOf(section).mapToItem(section, 0, 0).x;
        compare(gripEdge - contentEdge, Tokens.spaceS + Geometry.scrollbarInset);
        compare(gripEdge - contentEdge, 10);
        const barEdge = barOf(section).mapToItem(section, 0, 0).x;
        verify(barEdge >= contentEdge, `bar at ${barEdge}, content ends at ${contentEdge}`);
    }

    function test_the_headings_focus_ring_stands_whole_beside_the_grip() {
        Prefs.theme = "light";
        const section = sectionFrom(sectionComponent, 1200, {
            title: "angeheftet"
        });
        const heading = findChild(section, "heading");
        section.focusHeading();
        tryVerify(() => heading.activeFocus);
        verifyRingBesideGrip(section, heading);
    }

    function test_the_focus_ring_of_a_row_as_wide_as_the_section_stands_whole_beside_the_grip() {
        Prefs.theme = "light";
        const section = sectionFrom(rowSectionComponent, 1200, {});
        verifyRingBesideGrip(section, findChild(section, "row"));
    }

    function verifyRingBesideGrip(section: var, host: var) {
        const ring = host.children.find(child => child instanceof FocusRing);
        verify(ring.visible);
        const grip = gripOf(section);
        const ringEdge = ring.mapToItem(section, ring.width, 0).x;
        const gripEdge = grip.mapToItem(section, 0, 0).x;
        compare(gripEdge - ringEdge, Tokens.spaceS + Geometry.scrollbarInset - Geometry.focusRingOffset - Geometry.focusRingWidth);
        verify(gripEdge > ringEdge);
        const middle = ring.mapToItem(section, 0, ring.height / 2).y;
        verify(middle < grip.y + grip.height, "the grip stands beside the ring");
        waitForRendering(section);
        const image = grabImage(section);
        verify(Qt.colorEqual(image.pixel(Math.round(ringEdge) - 1, Math.round(middle)), Tokens.color.focus), "the ring's trailing side is drawn");
    }

    function test_a_wheel_over_the_grip_scrolls_the_section_by_the_step_inside_it() {
        const panorama = createTemporaryObject(panoramaComponent, testCase);
        const section = findChild(panorama, "only");
        tryVerify(() => section.height > 0 && gripOf(section) !== null);
        const grip = gripOf(section);
        const at = grip.mapToItem(testCase, grip.width / 2, grip.height / 2);
        mouseWheel(testCase, at.x, at.y, 0, -120);
        compare(section.contentY, Application.styleHints.wheelScrollLines * Geometry.wheelLinePixels);
        verify(grip.y > 0, "the grip follows the wheel");
    }

    function test_the_bar_and_its_loader_are_no_parts_of_a_places_turn() {
        compare(barOf(sectionOf(100)).children.filter(child => child.turnsWhole === false).length, 1);
        compare(gripOf(sectionOf(1200)).turnsWhole, false);
    }

    Component {
        id: sheetComponent

        Rectangle {
            width: 420
            height: 440
            color: Tokens.color.bg

            Panorama {
                width: parent.width
                height: parent.height
                placeWidth: 900
                viewportHeight: 800

                Section {
                    objectName: "sheetSection"
                    title: "angeheftet"
                    sectionWidth: 2 * (Tokens.tileUnit + Tokens.spaceS)

                    TileGrid {
                        width: parent.width
                        columns: 2

                        Tile {}
                        Tile {}
                        Tile {}
                        Tile {}
                        Tile {}
                        Tile {}
                    }
                }
            }
        }
    }

    function test_the_contact_sheet_shows_the_grip_beside_the_tiles_with_the_headings_ring_in_light_and_dark() {
        if (!ContactSheets.wanted)
            skip("contact sheets render on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const sheet = createTemporaryObject(sheetComponent, testCase);
            const section = findChild(sheet, "sheetSection");
            tryVerify(() => gripOf(section) !== null);
            section.focusHeading();
            waitForRendering(sheet);
            grabImage(sheet).save(`scrollbar-sheet-${theme}.png`);
        }
    }
}
