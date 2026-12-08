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
    width: 700
    height: 500

    readonly property real boxHeight: 400

    Component {
        id: sectionComponent

        Section {
            id: section

            property real tall: 1200

            width: 300
            height: testCase.boxHeight

            Item {
                objectName: "content"
                width: parent.width
                height: section.tall
            }
        }
    }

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
        return createTemporaryObject(sectionComponent, testCase, {
            tall: tall
        });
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
    }

    function test_the_grip_is_rektas_thickness_square_and_stands_at_the_trailing_edge() {
        const section = sectionOf(1200);
        const grip = gripOf(section);
        compare(grip.width, Tokens.scrollbarThickness);
        compare(grip.radius, 0);
        compare(grip.mapToItem(section, 0, 0).x + grip.width, section.width);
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
        const overflows = sectionOf(testCase.boxHeight - 2 * Tokens.spaceXl + 2);
        verify(gripOf(overflows) !== null);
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

    function test_the_grip_takes_the_press_so_the_content_below_gets_none() {
        const section = sectionOf(1200);
        const bar = barOf(section);
        mousePress(bar, bar.width / 2, 5);
        compare(bar.children.find(child => child instanceof MouseArea).pressed, true);
        mouseRelease(bar, bar.width / 2, 5);
    }

    function test_the_content_is_as_wide_with_the_grip_as_without() {
        const fits = sectionOf(100);
        const overflows = sectionOf(1200);
        compare(findChild(overflows, "content").width, findChild(fits, "content").width);
        compare(overflows.contentItem.width, fits.contentItem.width);
    }

    function test_the_grip_clears_the_content_by_the_width_the_section_keeps_free() {
        const section = sectionOf(1200);
        const content = findChild(section, "content");
        const contentEdge = content.mapToItem(section, content.width, 0).x;
        const gripEdge = gripOf(section).mapToItem(section, 0, 0).x;
        verify(gripEdge >= contentEdge, `grip at ${gripEdge}, content ends at ${contentEdge}`);
        const barEdge = barOf(section).mapToItem(section, 0, 0).x;
        verify(barEdge >= contentEdge, `bar at ${barEdge}, content ends at ${contentEdge}`);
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

    function test_a_section_that_stops_overflowing_loses_its_grip() {
        const section = sectionOf(1200);
        verify(gripOf(section) !== null);
        section.tall = 100;
        tryVerify(() => gripOf(section) === null);
    }

    Component {
        id: sheetComponent

        Rectangle {
            width: 340
            height: 440
            color: Tokens.color.bg

            Section {
                x: Tokens.spaceS
                width: 300
                height: 440
                title: "angeheftet"

                Item {
                    width: parent.width
                    height: 1200
                }
            }
        }
    }

    function test_the_contact_sheet_shows_the_grip_in_light_and_dark() {
        if (!ContactSheets.wanted)
            skip("contact sheets render on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const sheet = createTemporaryObject(sheetComponent, testCase);
            waitForRendering(sheet);
            grabImage(sheet).save(`scrollbar-sheet-${theme}.png`);
        }
    }
}
