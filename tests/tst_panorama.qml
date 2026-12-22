pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets

TestCase {
    id: testCase

    name: "Panorama"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1400
    height: 1000

    readonly property real sectionWidth: 3 * Tokens.tileUnit + 2 * Tokens.spaceS + 2 * Tokens.spaceXl
    readonly property list<string> titles: ["running", "pinned", "today", "recent", "all"]

    // A section whose content is `tall` high, so it scrolls within itself when that is more than the panorama's box.
    Component {
        id: sectionComponent

        Section {
            id: section

            property real tall: 1200

            Item {
                width: parent.width
                height: section.tall
            }
        }
    }

    Component {
        id: panoramaComponent

        Panorama {
            width: 1400
            height: 500
            viewportHeight: 800
        }
    }

    Component {
        id: stripAndPanoramaComponent

        Item {
            property alias strip: strip
            property alias panorama: panorama

            width: 1400
            height: 600

            Pivot {
                id: strip

                width: parent.width
                placeWidth: 1400
                viewportHeight: 800
                level: "nav"
                titles: testCase.titles
            }
            Panorama {
                id: panorama

                y: strip.height
                width: 1400
                height: 500
                placeWidth: 1400
                viewportHeight: 800
                sectionStrip: strip
            }
        }
    }

    Component {
        id: wideComponent

        Item {
            property alias strip: strip
            property alias facets: facets
            property alias inner: inner

            width: 1400
            height: 700

            Pivot {
                id: strip

                width: parent.width
                placeWidth: 1400
                viewportHeight: 800
                level: "facet"
                titles: ["one", "two", "three", "four"]
            }
            Facets {
                id: facets

                y: strip.height
                width: parent.width
                height: 500
                facetStrip: strip

                Rectangle {
                    objectName: "facet0"
                    anchors.fill: parent
                    color: Tokens.color.surface
                }
                Rectangle {
                    objectName: "facet1"
                    anchors.fill: parent
                    color: Tokens.color.surface
                }
                Item {
                    objectName: "facet2"
                    anchors.fill: parent

                    Item {
                        id: inner

                        objectName: "inner2"
                        activeFocusOnTab: true
                        width: 20
                        height: 20
                    }
                }
                Rectangle {
                    objectName: "facet3"
                    anchors.fill: parent
                    color: Tokens.color.surface
                }
            }
        }
    }

    Component {
        id: sheetComponent

        Rectangle {
            property bool overflowing: false

            width: 1400
            height: 2 * 440 + 3 * Tokens.spaceL
            color: Tokens.color.bg

            Column {
                x: 0
                y: Tokens.spaceL
                spacing: Tokens.spaceL

                Repeater {
                    model: [2, 5]

                    delegate: Item {
                        id: block

                        required property int modelData

                        width: 1400
                        height: 440

                        Pivot {
                            id: strip

                            x: Tokens.spaceXl
                            width: parent.width - 2 * Tokens.spaceXl
                            placeWidth: 1400
                            viewportHeight: 800
                            level: "nav"
                            titles: testCase.titles.slice(0, block.modelData)
                        }
                        Panorama {
                            id: panorama

                            objectName: `panorama-${block.modelData}`
                            y: strip.height
                            width: parent.width
                            height: 380
                            placeWidth: 1400
                            viewportHeight: 800
                            sectionStrip: strip

                            Component.onCompleted: {
                                if (block.modelData > 2)
                                    goTo(2, false, true);
                            }

                            Section {
                                title: "running"

                                TileGrid {
                                    columns: 3
                                    Tile {
                                        status: "success"
                                        columns: 2
                                    }
                                    Tile {}
                                    Tile {
                                        status: "warning"
                                    }
                                    Tile {
                                        opens: true
                                    }
                                }
                            }
                            Section {
                                title: "pinned"

                                TileGrid {
                                    columns: 3
                                    Tile {
                                        opens: true
                                    }
                                    Tile {
                                        status: "info"
                                    }
                                    Tile {
                                        status: "error"
                                    }
                                }
                            }
                            Section {
                                title: "today"
                                visible: block.modelData > 2

                                TileGrid {
                                    columns: 3
                                    Tile {
                                        rows: 2
                                    }
                                    Tile {}
                                    Tile {
                                        status: "info"
                                    }
                                }
                            }
                            Section {
                                title: "recent"
                                visible: block.modelData > 2

                                Body {
                                    width: parent.width
                                    text: "Sections are sized in tile units: a wider window shows more of them, never wider ones."
                                }
                            }
                            Section {
                                title: "all"
                                visible: block.modelData > 2

                                Body {
                                    width: parent.width
                                    text: "The last section can reach the left edge."
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.density = "auto";
    }

    // A wheel event as Qt hands it over: pixel deltas point against the web's, the pointer at x, y.
    function wheelEvent(dy, props) {
        return Object.assign({
            x: 300,
            y: 200,
            angleDelta: Qt.point(0, 0),
            pixelDelta: Qt.point(0, -dy),
            modifiers: 0
        }, props);
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    function makePanorama(count, tall) {
        const panorama = createTemporaryObject(panoramaComponent, testCase);
        for (let k = 0; k < count; k++)
            sectionComponent.createObject(panorama.sectionParent, {
                title: `section ${k}`,
                tall: tall ?? 1200
            });
        return panorama;
    }

    // The sections' content comes in a Column, which lays out on the next frame.
    function settled(panorama) {
        const first = panorama.sectionParent.children[0];
        tryVerify(() => first.contentHeight > 2 * Tokens.spaceXl + 10);
        waitForRendering(panorama);
    }

    function sectionAt(panorama, k) {
        return panorama.sectionParent.children[k];
    }

    // The latch's questions, answered from a script, for the rules on their own.
    function hostOf(inner, panRoom) {
        return {
            innerAt: () => inner,
            room: () => inner !== null && inner.room,
            panRoom: () => panRoom
        };
    }

    function test_sections_are_as_wide_as_three_tiles_with_their_gaps_and_a_wider_window_shows_more_of_them() {
        const panorama = makePanorama(5, 100);
        compare(sectionAt(panorama, 0).width, sectionWidth);
        compare(sectionWidth, 622);
        compare(sectionAt(panorama, 0).x, Tokens.spaceXl);
        compare(sectionAt(panorama, 1).x, Tokens.spaceXl + sectionWidth + panorama.gap);
        panorama.width = 2200;
        compare(sectionAt(panorama, 0).width, sectionWidth);
        verify(sectionAt(panorama, 2).x + sectionWidth + Tokens.spaceXl <= 2200, "a third section is now in sight");
    }

    function test_a_section_can_ask_for_a_width_of_its_own() {
        const panorama = makePanorama(2, 100);
        sectionAt(panorama, 0).sectionWidth = 900;
        compare(sectionAt(panorama, 0).width, 900);
        compare(sectionAt(panorama, 1).x, Tokens.spaceXl + 900 + Tokens.spaceXl);
        compare(sectionAt(panorama, 1).width, sectionWidth);
    }

    function test_a_section_is_as_high_as_the_panorama_and_scrolls_within_itself() {
        const panorama = makePanorama(2);
        settled(panorama);
        compare(sectionAt(panorama, 0).height, 500);
        verify(sectionAt(panorama, 0).contentHeight > 500);
        compare(panorama.scroller.contentHeight, 500, "the panorama is never taller than its box");
    }

    function test_when_every_section_fits_nothing_scrolls_and_a_jump_stays_at_the_start() {
        Prefs.motion = "off";
        const panorama = makePanorama(2, 100);
        verify(panorama.fit);
        compare(panorama.scroller.contentWidth, panorama.width, "no spacer behind the last section");
        verify(!panorama.scroller.interactive);
        verify(!panorama.handleWheel(wheelEvent(300), 0), "the wheel is not taken");
        panorama.goTo(1, false, false);
        compare(panorama.currentIndex, 1);
        compare(panorama.scroller.contentX, 0);
    }

    function test_a_gesture_that_begins_at_an_end_says_so_once_and_one_with_room_does_not() {
        const panorama = makePanorama(2, 100);
        const spy = createTemporaryObject(spyComponent, testCase, {
            target: panorama,
            signalName: "pastEnd"
        });
        panorama.handleWheel(wheelEvent(300), 0);
        compare(spy.count, 1, "a panorama that fits has both ends");
        compare(spy.signalArguments[0][0], true);
        panorama.handleWheel(wheelEvent(300), 50);
        compare(spy.count, 1, "the same gesture");
        panorama.handleWheel(wheelEvent(-300), 1000);
        compare(spy.count, 2);
        compare(spy.signalArguments[1][0], false);
        const wide = makePanorama(5, 100);
        spy.target = wide;
        spy.clear();
        wide.handleWheel(wheelEvent(100), 0);
        compare(spy.count, 0, "it scrolls instead");
    }

    function test_a_section_takes_its_heading_size_from_its_place_with_rektas_as_the_default() {
        const panorama = makePanorama(1, 100);
        const section = sectionAt(panorama, 0);
        const heading = findChild(section, "heading");
        const sizeOf = token => Math.floor(Tokens.fluid(token, section.placeWidth));
        verify(sizeOf(Tokens.fontSizeTitle) !== sizeOf(Tokens.fontSizeGroup), "the place's size differs from Rekta's");
        compare(heading.font.pixelSize, sizeOf(Tokens.fontSizeGroup));
        section.headingToken = Tokens.fontSizeTitle;
        compare(heading.font.pixelSize, sizeOf(Tokens.fontSizeTitle));
    }

    Component {
        id: twoBlocksComponent

        Section {
            title: "two blocks"
            width: 400

            Rectangle {
                objectName: "first"
                width: 100
                height: 30
            }
            Rectangle {
                objectName: "second"
                width: 100
                height: 40
            }
        }
    }

    function test_a_section_stands_space_xl_from_its_edges_its_heading_space_l_above_what_follows_and_its_blocks_space_m_apart() {
        const section = createTemporaryObject(twoBlocksComponent, testCase);
        const heading = findChild(section, "heading");
        const first = findChild(section, "first");
        const second = findChild(section, "second");
        const top = item => item.mapToItem(section, 0, 0).y;
        tryVerify(() => top(second) > top(first));
        compare(top(heading), Tokens.spaceXl);
        compare(top(first), top(heading) + heading.height + Tokens.spaceL);
        compare(top(second), top(first) + first.height + Tokens.spaceM);
        compare(section.implicitHeight, top(second) + second.height + Tokens.spaceXl);
    }

    function test_a_section_without_a_title_starts_its_first_block_space_xl_from_its_top() {
        const section = createTemporaryObject(twoBlocksComponent, testCase, { title: "" });
        const first = findChild(section, "first");
        tryVerify(() => findChild(section, "second").mapToItem(section, 0, 0).y > 0);
        compare(first.mapToItem(section, 0, 0).y, Tokens.spaceXl);
    }

    function test_a_jump_aligns_a_section_flush_left_or_as_far_as_the_panorama_scrolls() {
        Prefs.motion = "off";
        const panorama = makePanorama(5, 100);
        verify(!panorama.fit);
        panorama.goTo(2, false, false);
        compare(panorama.scroller.contentX, sectionAt(panorama, 2).x - Tokens.spaceXl);
        panorama.goTo(4, false, false);
        compare(panorama.scroller.contentX, panorama.scroller.contentWidth - panorama.width, "the last reaches the left edge");
        compare(sectionAt(panorama, 4).x - panorama.scroller.contentX, Tokens.spaceXl);
        panorama.goTo(0, false, false);
        compare(panorama.scroller.contentX, 0);
    }

    function test_the_end_spacer_lets_the_last_section_reach_the_left_edge_and_no_further() {
        const panorama = makePanorama(3, 100);
        const spacer = Math.max(0, 1400 - 2 * Tokens.spaceXl - sectionWidth - panorama.gap);
        const reach = Tokens.spaceXl + 3 * sectionWidth + 2 * panorama.gap;
        compare(panorama.scroller.contentWidth, reach + panorama.gap + spacer + Tokens.spaceXl);
    }

    // Never flush at the edge (layout.md:77–86; rekta.js spread(), :1129–1153). Five sections of 622 px, the inset 48.

    // The window's edge with the first section at the start lies at least space-xl inside one section.
    function edgeInsideASection(panorama: var): bool {
        const edge = panorama.width;
        return panorama.sectionItems().some(section => section.x + Tokens.spaceXl <= edge && edge <= section.x + section.width - Tokens.spaceXl);
    }

    function gapsBetween(panorama: var): var {
        const sections = panorama.sectionItems();
        return sections.slice(1).map((section, k) => section.x - sections[k].x - sections[k].width);
    }

    function test_where_the_windows_edge_would_fall_in_a_gap_or_near_a_sections_end_the_gap_changes_by_as_little_as_it_takes_data() {
        return [
            {
                tag: "1400 px: the edge 12 px into the third section, the gap narrows to 30",
                width: 1400,
                gap: 30
            },
            {
                tag: "1293 px: one pixel past space-xl before the second section's end, the gap widens to 49",
                width: 1293,
                gap: 49
            },
            {
                tag: "1435 px: one pixel short of space-xl into the third section, the gap narrows to 47",
                width: 1435,
                gap: 47
            },
            {
                tag: "1360 px: 10 px would be nearer, but never below space-m, so 116",
                width: 1360,
                gap: 116
            },
            {
                tag: "2019 px: of 19 and 77, as far from space-xl, the first found",
                width: 2019,
                gap: 19
            },
            {
                tag: "two sections at 1316 px: of 24 and 72, as far from space-xl, the first found, and both fit",
                width: 1316,
                count: 2,
                gap: 24,
                fit: true
            },
            {
                tag: "three sections at 1963 px: 48.5 rounded up, so the second section reaches space-xl past the edge",
                width: 1963,
                count: 3,
                gap: 49
            },
            {
                tag: "three sections at 1985 px: 60, nearer than the 35 that fits all of them, rounded down from 35.5",
                width: 1985,
                count: 3,
                gap: 60
            },
            {
                tag: "two sections at 1293 px: the last section's own way, 49",
                width: 1293,
                count: 2,
                gap: 49
            },
            {
                tag: "three sections at 1372 px: exactly space-m is allowed",
                width: 1372,
                count: 3,
                gap: 16
            }
        ];
    }

    function test_where_the_windows_edge_would_fall_in_a_gap_or_near_a_sections_end_the_gap_changes_by_as_little_as_it_takes(data) {
        const panorama = makePanorama(data.count ?? 5, 100);
        panorama.width = data.width;
        compare(panorama.gap, data.gap);
        compare(gapsBetween(panorama), Array(panorama.sectionItems().length - 1).fill(data.gap), "the gaps stay even");
        verify(panorama.gap >= Tokens.spaceM);
        compare(panorama.fit, data.fit ?? false);
        verify(panorama.fit || edgeInsideASection(panorama), `the edge at ${data.width} px lies inside a section`);
    }

    function test_where_the_edge_already_lies_space_xl_inside_a_section_or_everything_fits_the_gap_stays_space_xl_data() {
        return [
            {
                tag: "upright 1080 px",
                width: 1080,
                count: 5
            },
            {
                tag: "1292 px: exactly space-xl before the second section's end",
                width: 1292,
                count: 5
            },
            {
                tag: "1436 px: exactly space-xl into the third section",
                width: 1436,
                count: 5
            },
            {
                tag: "1600 px",
                width: 1600,
                count: 5
            },
            {
                tag: "1920 px",
                width: 1920,
                count: 5
            },
            {
                tag: "1400 px with two sections that fit",
                width: 1400,
                count: 2
            },
            {
                tag: "2009 px: three sections fit within the pixel Rekta allows",
                width: 2009,
                count: 3
            }
        ];
    }

    function test_where_the_edge_already_lies_space_xl_inside_a_section_or_everything_fits_the_gap_stays_space_xl(data) {
        const panorama = makePanorama(data.count, 100);
        panorama.width = data.width;
        compare(panorama.gap, Tokens.spaceXl);
        compare(sectionAt(panorama, 1).x, Tokens.spaceXl + sectionWidth + Tokens.spaceXl);
        verify(panorama.fit || edgeInsideASection(panorama));
    }

    function test_a_last_section_cut_by_less_than_space_xl_fits_whole_with_a_smaller_gap_and_nothing_scrolls() {
        const panorama = makePanorama(3, 100);
        panorama.width = 1990;
        compare(panorama.gap, 38, "62 would put the edge space-xl inside the last section, 38 is nearer and fits");
        verify(panorama.fit);
        compare(panorama.scroller.contentWidth, 1990);
        verify(!panorama.scroller.interactive);
        compare(sectionAt(panorama, 2).x + sectionWidth, 1990, "whole, up to the window's edge");
    }

    function test_a_width_changed_while_the_panorama_is_hidden_keeps_the_section_being_read_flush_left_as_it_shows() {
        const panorama = makePanorama(5, 100);
        panorama.width = 1600;
        panorama.goTo(2, false, true);
        compare(panorama.scroller.contentX, 1340);
        panorama.visible = false;
        panorama.width = 1400;
        panorama.visible = true;
        compare(panorama.gap, 30);
        compare(sectionAt(panorama, 2).x, 1352);
        compare(panorama.scroller.contentX, 1304, "the third section stands at the inset");
        compare(panorama.currentIndex, 2);
    }

    // Hidden, every section counts, a wide one hidden for itself too; only the layout that shows decides where to read.
    function test_a_width_changed_while_hidden_jumps_by_the_layout_that_shows_not_by_the_hidden_one() {
        const panorama = makePanorama(5, 100);
        sectionAt(panorama, 0).sectionWidth = 900;
        sectionAt(panorama, 0).visible = false;
        panorama.width = 1600;
        panorama.goTo(2, false, true);
        panorama.visible = false;
        panorama.width = 1400;
        panorama.visible = true;
        compare(panorama.gap, 30);
        compare(sectionAt(panorama, 3).x, 1352);
        compare(panorama.scroller.contentX, 1304, "the third section that shows stands at the inset");
    }

    function test_a_stacked_panorama_and_the_row_of_wide_facets_keep_a_gap_of_space_xl() {
        const stacked = makePanorama(5, 100);
        stacked.placeWidth = 700;
        stacked.width = 1400;
        verify(!stacked.sideways);
        compare(stacked.gap, Tokens.spaceXl);
        const facets = makePanorama(5, 100);
        facets.facetRow = true;
        facets.width = 1352;
        compare(facets.gap, Tokens.spaceXl, "the same edge as a panorama of 1400 px with its inset, which would narrow to 30");
        compare(sectionAt(facets, 1).x, sectionWidth + Tokens.spaceXl);
    }

    function test_a_change_of_width_spreads_the_gap_again_and_keeps_the_section_being_read_flush_left_at_once() {
        Prefs.motion = "on";
        const panorama = makePanorama(5, 100);
        panorama.width = 1600;
        panorama.goTo(2, false, true);
        compare(panorama.scroller.contentX, 1340);
        panorama.width = 1400;
        compare(panorama.gap, 30);
        compare(panorama.scroller.contentX, 1304, "the third section still stands at the inset");
        verify(!panorama.gliding, "no motion");
        compare(panorama.currentIndex, 2);
        panorama.width = 1600;
        compare(panorama.scroller.contentX, 1340);
    }

    // The wheel latch, rules 1 to 6 (layout.md:137–165; rekta.js:1088–1112).

    function test_events_closer_than_the_latch_are_one_gesture_however_long_it_lasts() {
        const down = {
            ctrl: false,
            shift: false,
            dx: 0,
            dy: 40
        };
        const host = hostOf(null, true);
        let routed = WheelLatch.route(null, down, 1000, Tokens.durationWheelLatch, host);
        verify(routed.fresh);
        const first = routed.gesture;
        for (const at of [1150, 1300, 1450]) {
            routed = WheelLatch.route(routed.gesture, down, at, Tokens.durationWheelLatch, host);
            verify(!routed.fresh, `at ${at}`);
        }
        compare(first.target, "pan");
        routed = WheelLatch.route(routed.gesture, down, 1450 + Tokens.durationWheelLatch, Tokens.durationWheelLatch, host);
        verify(!routed.fresh, "exactly the latch apart is still the same gesture");
        routed = WheelLatch.route(routed.gesture, down, 1450 + 2 * Tokens.durationWheelLatch + 1, Tokens.durationWheelLatch, host);
        verify(routed.fresh, "more than the latch apart starts another");
        compare(Tokens.durationWheelLatch, 200);
    }

    function test_rule_1_a_gesture_that_starts_on_a_scroller_with_room_belongs_to_it() {
        const inner = {
            room: true
        };
        const down = {
            ctrl: false,
            shift: false,
            dx: 0,
            dy: 40
        };
        let routed = WheelLatch.route(null, down, 0, 200, hostOf(inner, true));
        compare(routed.action, "inner");
        compare(routed.gesture.inner, inner);
        inner.room = false;
        routed = WheelLatch.route(routed.gesture, down, 100, 200, hostOf(inner, true));
        compare(routed.action, "swallow", "at its end the rest of the gesture is swallowed, never sideways");
        routed = WheelLatch.route(routed.gesture, down, 250, 200, hostOf(inner, true));
        compare(routed.action, "swallow", "the gesture is still alive 150 ms later");
        routed = WheelLatch.route(routed.gesture, down, 700, 200, hostOf(null, true));
        compare(routed.action, "pan", "the next gesture finds no room inside and moves the panorama");
    }

    function test_rule_2_a_gesture_that_starts_on_the_panorama_keeps_moving_it_over_scrollable_sections() {
        const down = {
            ctrl: false,
            shift: false,
            dx: 0,
            dy: 40
        };
        let routed = WheelLatch.route(null, down, 0, 200, hostOf(null, true));
        compare(routed.action, "pan");
        routed = WheelLatch.route(routed.gesture, down, 100, 200, hostOf({
            room: true
        }, true));
        compare(routed.action, "pan", "a section that could scroll passes under the pointer");
        routed = WheelLatch.route(routed.gesture, down, 400, 200, hostOf({
            room: true
        }, true));
        compare(routed.action, "inner", "inner scroll gets the next gesture");
    }

    function test_rule_3_horizontal_input_and_shift_wheel_stay_native() {
        const host = hostOf({
            room: true
        }, true);
        compare(WheelLatch.route(null, {
            ctrl: false,
            shift: false,
            dx: 40,
            dy: 5
        }, 0, 200, host).action, "pass");
        compare(WheelLatch.route(null, {
            ctrl: false,
            shift: false,
            dx: 40,
            dy: 40
        }, 0, 200, host).action, "pass", "equal is horizontal");
        compare(WheelLatch.route(null, {
            ctrl: false,
            shift: true,
            dx: 0,
            dy: 40
        }, 0, 200, host).action, "pass");
        const gesture = WheelLatch.route(null, {
            ctrl: false,
            shift: false,
            dx: 40,
            dy: 5
        }, 0, 200, host).gesture;
        compare(gesture.target, "native");
        compare(WheelLatch.route(gesture, {
            ctrl: false,
            shift: false,
            dx: 0,
            dy: 40
        }, 100, 200, host).action, "pass", "a native gesture stays native");
    }

    function test_rule_3_a_horizontal_event_inside_a_gesture_is_native_without_ending_it() {
        const down = {
            ctrl: false,
            shift: false,
            dx: 0,
            dy: 40
        };
        let routed = WheelLatch.route(null, down, 0, 200, hostOf(null, true));
        routed = WheelLatch.route(routed.gesture, {
            ctrl: false,
            shift: false,
            dx: 40,
            dy: 0
        }, 100, 200, hostOf(null, true));
        compare(routed.action, "pass");
        routed = WheelLatch.route(routed.gesture, down, 200, 200, hostOf(null, true));
        compare(routed.action, "pan");
        verify(!routed.fresh);
    }

    function test_rule_4_at_either_end_the_wheel_falls_through() {
        const down = {
            ctrl: false,
            shift: false,
            dx: 0,
            dy: 40
        };
        const up = {
            ctrl: false,
            shift: false,
            dx: 0,
            dy: -40
        };
        compare(WheelLatch.route(null, down, 0, 200, hostOf(null, false)).action, "pass");
        compare(WheelLatch.route(null, up, 0, 200, hostOf(null, false)).action, "pass");
    }

    function test_rule_5_ctrl_wheel_zooms_and_does_not_touch_the_gesture() {
        const routed = WheelLatch.route(null, {
            ctrl: true,
            shift: false,
            dx: 0,
            dy: 40
        }, 0, 200, hostOf(null, true));
        compare(routed.action, "pass");
        compare(routed.gesture, null);
        verify(!routed.fresh);
    }

    function test_a_plain_vertical_wheel_moves_the_panorama_sideways_by_what_it_turned() {
        const panorama = makePanorama(5, 100);
        verify(panorama.handleWheel(wheelEvent(120), 0));
        compare(panorama.scroller.contentX, 120);
        verify(panorama.handleWheel(wheelEvent(-50), 50));
        compare(panorama.scroller.contentX, 70);
    }

    function test_a_wheel_notch_is_the_platforms_lines_of_sixteen_pixels() {
        const panorama = makePanorama(5, 100);
        const lines = Application.styleHints.wheelScrollLines;
        verify(panorama.handleWheel(wheelEvent(0, {
            angleDelta: Qt.point(0, -120)
        }), 0));
        compare(panorama.scroller.contentX, lines * Geometry.wheelLinePixels);
    }

    function test_the_wheel_through_the_window_moves_the_panorama() {
        const panorama = makePanorama(5, 100);
        waitForRendering(panorama);
        mouseWheel(panorama, 300, 200, 0, -120);
        tryVerify(() => panorama.scroller.contentX > 0);
    }

    function test_rule_1_in_the_panorama_a_section_with_room_scrolls_and_the_panorama_stays() {
        const panorama = makePanorama(5);
        settled(panorama);
        const section = sectionAt(panorama, 0);
        panorama.handleWheel(wheelEvent(100, {
            x: 100
        }), 0);
        compare(section.contentY, 100);
        compare(panorama.scroller.contentX, 0);
    }

    function test_rule_1_at_the_end_of_a_section_the_rest_of_the_gesture_is_swallowed() {
        const panorama = makePanorama(5);
        settled(panorama);
        const section = sectionAt(panorama, 0);
        const most = section.contentHeight - section.height;
        section.contentY = most - 30;
        verify(panorama.handleWheel(wheelEvent(20, {
            x: 100
        }), 0));
        verify(panorama.handleWheel(wheelEvent(100, {
            x: 100
        }), 100), "taken by the section");
        compare(section.contentY, most);
        verify(panorama.handleWheel(wheelEvent(100, {
            x: 100
        }), 150), "swallowed at its end");
        compare(panorama.scroller.contentX, 0, "it never turns into a sideways move");
        verify(panorama.handleWheel(wheelEvent(100, {
            x: 100
        }), 150 + Tokens.durationWheelLatch + 1));
        compare(panorama.scroller.contentX, 100, "the next gesture finds no room inside: the panorama moves");
    }

    function test_rule_2_a_gesture_on_a_section_without_room_keeps_moving_the_panorama_over_the_next_one() {
        const panorama = makePanorama(5);
        settled(panorama);
        const first = sectionAt(panorama, 0);
        first.contentY = first.contentHeight - first.height;
        panorama.handleWheel(wheelEvent(50, {
            x: 100
        }), 0);
        compare(panorama.scroller.contentX, 50);
        const second = sectionAt(panorama, 1);
        const over = second.x - panorama.scroller.contentX + 100;
        panorama.handleWheel(wheelEvent(50, {
            x: over
        }), 100);
        compare(second.contentY, 0, "the section under the pointer is not scrolled");
        compare(panorama.scroller.contentX, 100);
        panorama.handleWheel(wheelEvent(50, {
            x: over
        }), 400);
        compare(second.contentY, 50, "the next gesture belongs to it");
    }

    function test_rule_3_horizontal_wheel_and_shift_wheel_are_not_latched() {
        const panorama = makePanorama(5);
        settled(panorama);
        verify(!panorama.handleWheel(wheelEvent(0, {
            pixelDelta: Qt.point(-40, 0)
        }), 0), "left to the items below");
        compare(panorama.scroller.contentX, 0);
        verify(panorama.handleWheel(wheelEvent(60, {
            modifiers: Qt.ShiftModifier,
            x: 100
        }), 1000));
        compare(panorama.scroller.contentX, 60, "Shift+wheel scrolls sideways, as a browser does");
        compare(sectionAt(panorama, 0).contentY, 0);
    }

    function test_rule_4_the_wheel_falls_through_at_both_ends_of_the_panorama() {
        const panorama = makePanorama(5, 100);
        verify(!panorama.handleWheel(wheelEvent(-100), 0), "up at the start");
        panorama.scroller.contentX = panorama.scroller.contentWidth - panorama.width;
        verify(!panorama.handleWheel(wheelEvent(100), 1000), "down at the end");
    }

    function test_rule_5_ctrl_wheel_is_left_to_zoom() {
        const panorama = makePanorama(5, 100);
        verify(!panorama.handleWheel(wheelEvent(100, {
            modifiers: Qt.ControlModifier
        }), 0));
        compare(panorama.scroller.contentX, 0);
    }

    function test_rule_6_compact_never_redirects() {
        const panorama = makePanorama(5, 100);
        panorama.width = 600;
        verify(!panorama.sideways);
        verify(!panorama.handleWheel(wheelEvent(100), 0));
        compare(panorama.scroller.contentX, 0);
    }

    function test_compact_stacks_the_sections_and_scrolls_vertically() {
        const panorama = makePanorama(3, 100);
        panorama.width = 600;
        settled(panorama);
        const first = sectionAt(panorama, 0);
        const second = sectionAt(panorama, 1);
        compare(first.x, Tokens.spaceM);
        compare(first.width, 600 - 2 * Tokens.spaceM);
        compare(first.y, 0);
        compare(second.y, first.height);
        compare(first.topSpace, Tokens.spaceXl);
        compare(second.topSpace, 0, "the second stands space-xl below the first, with no line between");
        compare(second.implicitHeight, second.contentItem.children[0].height + Tokens.spaceXl);
        verify(!first.interactive, "a stacked section does not scroll within itself");
        verify(panorama.scroller.contentHeight > panorama.height);
        compare(panorama.scroller.contentWidth, 600);
    }

    // Five stacked sections, each 400 px of content under its heading, in a 600 × 500 box of a 900 px high window.
    function makeStacked() {
        const panorama = makePanorama(5, 400);
        panorama.width = 600;
        panorama.viewportHeight = 900;
        settled(panorama);
        verify(!panorama.sideways);
        return panorama;
    }

    function test_stacked_the_mark_moves_to_a_section_once_its_top_is_300_px_into_a_900_px_window_scrolling_down_and_up() {
        const panorama = makeStacked();
        const tops = [0, 1, 2, 3, 4].map(k => sectionAt(panorama, k).y);
        verify(tops[4] - 300 <= panorama.mostScroll(), "every top can come 300 px near");
        for (let k = 1; k < 5; k++) {
            panorama.scroller.contentY = tops[k] - 301;
            compare(panorama.currentIndex, k - 1, `down, section ${k} 301 px below the top`);
            panorama.scroller.contentY = tops[k] - 300;
            compare(panorama.currentIndex, k, `down, section ${k} 300 px below the top`);
        }
        for (let k = 4; k > 0; k--) {
            panorama.scroller.contentY = tops[k] - 300;
            compare(panorama.currentIndex, k, `up, section ${k} 300 px below the top`);
            panorama.scroller.contentY = tops[k] - 301;
            compare(panorama.currentIndex, k - 1, `up, section ${k} 301 px below the top`);
        }
    }

    function test_stacked_a_first_section_that_shrinks_under_a_still_view_hands_the_mark_to_the_one_below() {
        const panorama = makeStacked();
        compare(panorama.currentIndex, 0);
        sectionAt(panorama, 0).tall = 100;
        tryVerify(() => sectionAt(panorama, 1).y < 300);
        compare(panorama.currentIndex, 1, "its top came within 300 px without a scroll");
        sectionAt(panorama, 0).tall = 400;
        tryVerify(() => sectionAt(panorama, 1).y > 300);
        compare(panorama.currentIndex, 0);
    }

    function test_stacked_page_down_and_up_scroll_by_the_500_px_in_view_and_home_and_end_go_to_the_top_and_the_bottom() {
        const panorama = makeStacked();
        const most = panorama.mostScroll();
        verify(most > 1000);
        panorama.forceActiveFocus();
        keyClick(Qt.Key_PageDown);
        compare(panorama.scroller.contentY, 500);
        keyClick(Qt.Key_PageDown);
        compare(panorama.scroller.contentY, 1000);
        keyClick(Qt.Key_PageUp);
        compare(panorama.scroller.contentY, 500);
        keyClick(Qt.Key_End);
        compare(panorama.scroller.contentY, most);
        compare(panorama.currentIndex, 4, "the mark follows");
        keyClick(Qt.Key_PageDown);
        compare(panorama.scroller.contentY, most, "no further than the bottom");
        keyClick(Qt.Key_PageUp);
        compare(panorama.scroller.contentY, most - 500);
        keyClick(Qt.Key_Home);
        compare(panorama.scroller.contentY, 0);
        compare(panorama.currentIndex, 0);
        keyClick(Qt.Key_PageUp);
        compare(panorama.scroller.contentY, 0, "no further than the top");
        verify(panorama.activeFocus, "the focus stays");
    }

    function test_stacked_page_keys_scroll_from_inside_a_section_where_home_and_end_are_not_the_panoramas() {
        const panorama = makeStacked();
        sectionAt(panorama, 0).focusHeading();
        keyClick(Qt.Key_PageDown);
        compare(panorama.scroller.contentY, 500);
        keyClick(Qt.Key_End);
        compare(panorama.scroller.contentY, 500);
        keyClick(Qt.Key_Home);
        compare(panorama.scroller.contentY, 500);
        keyClick(Qt.Key_PageUp);
        compare(panorama.scroller.contentY, 0);
        verify(sectionAt(panorama, 0).headingFocused);
    }

    function test_stacked_page_keys_with_alt_ctrl_or_meta_are_not_the_panoramas() {
        const panorama = makeStacked();
        panorama.forceActiveFocus();
        for (const modifier of [Qt.AltModifier, Qt.ControlModifier, Qt.MetaModifier]) {
            keyClick(Qt.Key_PageDown, modifier);
            compare(panorama.scroller.contentY, 0);
        }
    }

    // Keys (navigation.md:635–637).

    function test_arrow_and_page_keys_jump_to_the_previous_and_next_section_flush_left() {
        Prefs.motion = "off";
        const panorama = makePanorama(5);
        panorama.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(panorama.currentIndex, 1);
        compare(panorama.scroller.contentX, sectionAt(panorama, 1).x - Tokens.spaceXl);
        keyClick(Qt.Key_PageDown);
        compare(panorama.currentIndex, 2);
        keyClick(Qt.Key_Left);
        compare(panorama.currentIndex, 1);
        keyClick(Qt.Key_PageUp);
        compare(panorama.currentIndex, 0);
        keyClick(Qt.Key_Left);
        compare(panorama.currentIndex, 0, "no wrap at the start");
    }

    function test_home_and_end_jump_to_the_first_and_the_last_section() {
        Prefs.motion = "off";
        const panorama = makePanorama(5, 100);
        panorama.forceActiveFocus();
        keyClick(Qt.Key_End);
        compare(panorama.currentIndex, 4);
        compare(panorama.scroller.contentX, panorama.scroller.contentWidth - panorama.width);
        keyClick(Qt.Key_Right);
        compare(panorama.currentIndex, 4, "no wrap at the end");
        keyClick(Qt.Key_Home);
        compare(panorama.currentIndex, 0);
        compare(panorama.scroller.contentX, 0);
    }

    function test_keys_with_alt_ctrl_or_meta_are_not_the_panoramas() {
        Prefs.motion = "off";
        const panorama = makePanorama(5);
        panorama.forceActiveFocus();
        for (const modifier of [Qt.AltModifier, Qt.ControlModifier, Qt.MetaModifier]) {
            keyClick(Qt.Key_Right, modifier);
            compare(panorama.currentIndex, 0);
        }
    }

    function test_keys_act_only_when_the_panorama_itself_has_the_focus() {
        Prefs.motion = "off";
        const panorama = makePanorama(5);
        sectionAt(panorama, 0).focusHeading();
        verify(sectionAt(panorama, 0).headingFocused);
        keyClick(Qt.Key_Right);
        compare(panorama.currentIndex, 0);
    }

    function test_a_panorama_that_fits_steps_through_its_sections_without_scrolling() {
        Prefs.motion = "off";
        const panorama = makePanorama(2);
        panorama.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(panorama.currentIndex, 1);
        compare(panorama.scroller.contentX, 0);
    }

    function test_in_the_strip_enter_aligns_the_section_and_gives_its_heading_the_focus() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`
            });
        place.strip.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(place.panorama.currentIndex, 1);
        compare(place.panorama.scroller.contentX, place.panorama.startOf(1), "an arrow only aligns");
        verify(!sectionAt(place.panorama, 1).headingFocused, "and leaves the focus on the strip");
        keyClick(Qt.Key_Return);
        verify(sectionAt(place.panorama, 1).headingFocused, "Enter moves the focus to the heading");
    }

    function test_enter_on_the_title_of_the_section_in_sight_still_moves_the_focus_to_its_heading() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`
            });
        place.strip.forceActiveFocus();
        keyClick(Qt.Key_Enter);
        verify(sectionAt(place.panorama, 0).headingFocused);
    }

    // The strip follows the scroll, and a press on it scrolls there (navigation.md:62–73; motion.md "Panorama scroll").

    function test_the_strip_follows_a_section_scrolled_into_view_by_wheel() {
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100
            });
        compare(place.strip.currentIndex, 0);
        place.panorama.handleWheel(wheelEvent(700), 0);
        compare(place.panorama.currentIndex, 1, "the section within a third of the edge");
        compare(place.strip.currentIndex, 1);
        place.panorama.handleWheel(wheelEvent(700), 1000);
        compare(place.strip.currentIndex, 2);
        place.panorama.handleWheel(wheelEvent(5000), 2000);
        compare(place.strip.currentIndex, 4, "at the end the last one");
        place.panorama.handleWheel(wheelEvent(-5000), 3000);
        compare(place.strip.currentIndex, 0);
    }

    function test_the_strip_follows_a_section_scrolled_into_view_by_touch() {
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100
            });
        place.panorama.scroller.contentX = sectionAt(place.panorama, 3).x - Tokens.spaceXl - 100;
        compare(place.strip.currentIndex, 3);
    }

    function test_at_the_start_the_strip_marks_the_first_section_however_narrow_the_sections_are() {
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100,
                sectionWidth: 300
            });
        verify(sectionAt(place.panorama, 1).x <= place.panorama.width / 3, "two leading edges lie in the first third");
        place.panorama.scroller.contentX = 100;
        compare(place.strip.currentIndex, 1);
        place.panorama.scroller.contentX = 0;
        compare(place.strip.currentIndex, 0);
    }

    function test_a_section_that_shows_while_the_view_stands_at_the_start_takes_the_mark_from_a_jump() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 3; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100
            });
        sectionAt(place.panorama, 0).visible = false;
        verify(place.panorama.fit);
        place.strip.select(1);
        compare(place.panorama.currentIndex, 1);
        sectionAt(place.panorama, 0).visible = true;
        compare(place.panorama.scroller.contentX, 0);
        compare(place.panorama.currentIndex, 0);
        compare(place.strip.currentIndex, 0);
    }

    function test_a_section_that_hides_before_the_one_read_leaves_the_view_and_marks_the_section_now_in_it() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100
            });
        place.strip.select(2);
        const read = place.panorama.scroller.contentX;
        sectionAt(place.panorama, 0).visible = false;
        compare(place.panorama.scroller.contentX, read);
        compare(place.panorama.sectionItems()[place.strip.currentIndex].title, "section 3");
    }

    function test_a_section_that_hides_during_a_jump_leaves_the_mark_on_the_section_where_the_glide_ends() {
        Prefs.motion = "on";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100
            });
        waitForRendering(place);
        place.strip.select(3);
        verify(place.panorama.gliding);
        sectionAt(place.panorama, 0).visible = false;
        tryCompare(place.panorama, "gliding", false, 2 * Tokens.durationPivotGlide);
        compare(place.panorama.scroller.contentX, place.panorama.mostScroll(), "the glide ends where it was going");
        compare(place.panorama.sectionItems()[place.strip.currentIndex].title, "section 4");
    }

    function test_a_panorama_that_is_away_keeps_its_mark_while_its_sections_change() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100,
                sectionWidth: 300
            });
        place.strip.select(1);
        place.visible = false;
        sectionComponent.createObject(place.panorama.sectionParent, {
            title: "section 5",
            tall: 100,
            sectionWidth: 300
        });
        compare(place.panorama.currentIndex, 1);
        compare(place.strip.currentIndex, 1);
    }

    function test_a_section_hidden_while_the_panorama_is_away_takes_no_room_once_it_shows_again() {
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100,
                sectionWidth: 300
            });
        const first = sectionAt(place.panorama, 0).x;
        place.visible = false;
        sectionAt(place.panorama, 0).visible = false;
        place.visible = true;
        compare(sectionAt(place.panorama, 1).x, first);
    }

    function test_a_wide_facet_chosen_stays_chosen_when_the_row_goes_narrow_and_wide_again() {
        Prefs.motion = "off";
        const place = createTemporaryObject(wideComponent, testCase);
        place.strip.select(2);
        place.facets.width = 1000;
        verify(!place.facets.wide);
        place.facets.width = 1400;
        verify(place.facets.wide);
        compare(place.strip.currentIndex, 2);
    }

    function test_a_press_on_the_strip_scrolls_there_in_the_glide_time_and_the_title_stays_chosen() {
        Prefs.motion = "on";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100
            });
        waitForRendering(place);
        place.strip.select(3);
        compare(place.strip.currentIndex, 3);
        verify(place.panorama.gliding);
        tryVerify(() => place.panorama.scroller.contentX > 0 && place.panorama.scroller.contentX < place.panorama.startOf(3), 1000, "on its way");
        compare(place.strip.currentIndex, 3, "sections that pass by do not take the mark");
        tryCompare(place.panorama.scroller, "contentX", place.panorama.startOf(3), 2 * Tokens.durationPivotGlide);
        compare(place.strip.currentIndex, 3);
    }

    function test_a_section_that_cannot_scroll_flush_left_stays_the_one_chosen_after_a_press() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100
            });
        place.strip.select(1);
        place.strip.select(4);
        compare(place.panorama.scroller.contentX, place.panorama.scroller.contentWidth - place.panorama.width);
        compare(place.strip.currentIndex, 4);
    }

    function test_a_wheel_after_a_jump_lets_the_strip_follow_again() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        for (let k = 0; k < 5; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100
            });
        place.strip.select(2);
        place.panorama.handleWheel(wheelEvent(-670), 0);
        compare(place.strip.currentIndex, 1);
    }

    function test_a_size_class_change_keeps_the_section_being_read() {
        Prefs.motion = "off";
        const panorama = makePanorama(5);
        settled(panorama);
        panorama.goTo(2, false, false);
        panorama.width = 600;
        compare(panorama.currentIndex, 2);
        fuzzyCompare(panorama.scroller.contentY, panorama.startOf(2), 1);
        panorama.width = 1400;
        compare(panorama.currentIndex, 2);
        compare(panorama.scroller.contentX, sectionAt(panorama, 2).x - Tokens.spaceXl);
    }

    function test_under_reduced_motion_a_jump_is_instant() {
        Prefs.motion = "off";
        const panorama = makePanorama(5);
        panorama.goTo(3, false, false);
        compare(panorama.scroller.contentX, sectionAt(panorama, 3).x - Tokens.spaceXl);
        verify(!panorama.gliding);
    }

    // The strip's own wheel (layout.md:167–170; rekta.js stripWheel()).

    function test_a_plain_vertical_wheel_over_a_strip_that_does_not_fit_moves_it_sideways() {
        const strip = createTemporaryObject(stripAndPanoramaComponent, testCase).strip;
        strip.width = 120;
        waitForRendering(strip);
        const flick = findChild(strip, "strip");
        flick.contentX = 0;
        verify(flick.contentWidth > flick.width);
        verify(strip.stripWheel(wheelEvent(30)));
        compare(flick.contentX, 30);
        verify(!strip.stripWheel(wheelEvent(30, {
            modifiers: Qt.ControlModifier
        })));
        verify(!strip.stripWheel(wheelEvent(30, {
            modifiers: Qt.ShiftModifier
        })));
        verify(!strip.stripWheel(wheelEvent(0, {
            pixelDelta: Qt.point(-30, 0)
        })));
        verify(!strip.stripWheel(wheelEvent(-30)) || flick.contentX === 0, "the start falls through only once there");
    }

    function test_a_strip_that_fits_does_not_take_the_wheel() {
        const strip = createTemporaryObject(stripAndPanoramaComponent, testCase).strip;
        verify(!strip.stripWheel(wheelEvent(30)));
    }

    function test_at_either_end_the_strip_lets_the_wheel_fall_through() {
        const strip = createTemporaryObject(stripAndPanoramaComponent, testCase).strip;
        strip.width = 120;
        waitForRendering(strip);
        const flick = findChild(strip, "strip");
        flick.contentX = 0;
        verify(!strip.stripWheel(wheelEvent(-30)));
        flick.contentX = flick.contentWidth - flick.width;
        verify(!strip.stripWheel(wheelEvent(30)));
    }

    // A wide facet pivot (navigation.md:58–75).

    function test_below_pivot_wide_one_facet_shows_at_a_time_and_a_pivot_that_picks_the_place_is_never_wide() {
        const place = createTemporaryObject(wideComponent, testCase);
        place.facets.width = Tokens.pivotWide - 1;
        verify(!place.facets.wide);
        verify(findChild(place.facets, "facet0").visible);
        verify(!findChild(place.facets, "facet1").visible);
        place.facets.width = Tokens.pivotWide;
        verify(place.facets.wide);
        place.strip.level = "nav";
        verify(!place.facets.wide, "a nav pivot never goes wide");
    }

    function test_from_pivot_wide_up_every_facet_shows_side_by_side_in_tile_units() {
        const place = createTemporaryObject(wideComponent, testCase);
        verify(place.facets.wide);
        for (let k = 0; k < 4; k++) {
            const facet = findChild(place.facets, `facet${k}`);
            verify(facet.visible, `facet ${k}`);
            compare(facet.parent.width, sectionWidth);
            compare(facet.width, sectionWidth, "the facet fills its place");
            compare(facet.parent.x, k * (sectionWidth + Tokens.spaceXl), "no inset in the row");
        }
    }

    function test_the_strip_stays_and_follows_the_facet_scrolled_into_view() {
        const place = createTemporaryObject(wideComponent, testCase);
        const row = findChild(place.facets, "row");
        verify(place.strip.visible);
        compare(place.strip.currentIndex, 0);
        row.scroller.contentX = row.sectionParent.children[1].x - 20;
        compare(place.strip.currentIndex, 1);
        row.scroller.contentX = row.scroller.contentWidth - row.width;
        compare(place.strip.currentIndex, 3, "at the end the last one");
    }

    function test_a_facet_chosen_on_the_strip_scrolls_to_the_leading_edge() {
        Prefs.motion = "off";
        const place = createTemporaryObject(wideComponent, testCase);
        const row = findChild(place.facets, "row");
        place.strip.select(2);
        compare(row.scroller.contentX, row.startOf(2));
        compare(place.strip.currentIndex, 2);
        place.strip.select(0);
        compare(row.scroller.contentX, 0);
    }

    function test_tab_on_the_strip_enters_the_facet_chosen_and_goes_on_through_it() {
        Prefs.motion = "off";
        const place = createTemporaryObject(wideComponent, testCase);
        place.strip.select(2);
        place.strip.forceActiveFocus();
        keyClick(Qt.Key_Tab);
        const slot = findChild(place.facets, "facet2").parent;
        verify(slot.activeFocus, "the facet chosen, not the first one");
        keyClick(Qt.Key_Tab);
        verify(place.inner.activeFocus, "and on from there through the facet");
    }

    function test_narrow_again_the_facets_are_back_in_their_holder_in_order() {
        Prefs.motion = "off";
        const place = createTemporaryObject(wideComponent, testCase);
        place.facets.width = 1000;
        verify(!place.facets.wide);
        const holder = findChild(place.facets, "holder");
        compare(holder.children.length, 4);
        compare(holder.children[2].objectName, "facet2");
        verify(holder.children[0].visible);
        verify(!holder.children[1].visible);
        place.strip.select(2);
        verify(holder.children[2].visible);
        verify(!holder.children[0].visible);
    }

    // A control in a section, to see where Tab and the focus lead.
    Component {
        id: controlComponent

        Item {
            width: 20
            height: 20
            activeFocusOnTab: true
        }
    }

    function makeWithControls(place) {
        for (let k = 0; k < 5; k++) {
            const section = sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100
            }) as Section;
            controlComponent.createObject(section.contentItem, {
                objectName: `control-${k}`,
                x: 10,
                y: 100
            });
        }
    }

    function test_after_enter_on_the_strip_tab_goes_on_inside_that_section() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        makeWithControls(place);
        place.strip.forceActiveFocus();
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Return);
        verify(sectionAt(place.panorama, 2).headingFocused);
        keyClick(Qt.Key_Tab);
        verify(findChild(place.panorama, "control-2").activeFocus, "the control of that section, not the first one");
    }

    function test_a_key_after_a_jump_by_the_strip_lets_the_strip_follow_the_scroll_again() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        makeWithControls(place);
        place.strip.select(4);
        place.panorama.scroller.contentX = 0;
        compare(place.strip.currentIndex, 4, "a jump wins over the follow until the user does something");
        place.panorama.forceActiveFocus();
        keyClick(Qt.Key_A);
        place.panorama.scroller.contentX = 100;
        compare(place.strip.currentIndex, 0);
    }

    function test_a_key_jump_is_followed_as_the_user_scrolls_on() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        makeWithControls(place);
        place.panorama.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(place.strip.currentIndex, 1);
        place.panorama.scroller.contentX = 0;
        compare(place.strip.currentIndex, 0, "a key does not hold the mark against the scroll");
    }

    function test_a_key_jump_glides_and_lands_flush_left_in_the_glide_time() {
        Prefs.motion = "on";
        const panorama = makePanorama(5, 100);
        panorama.forceActiveFocus();
        keyClick(Qt.Key_End);
        compare(panorama.currentIndex, 4);
        verify(panorama.gliding);
        tryVerify(() => panorama.scroller.contentX > 0 && panorama.scroller.contentX < panorama.startOf(4), 1000, "on its way");
        tryCompare(panorama.scroller, "contentX", panorama.startOf(4), 2 * Tokens.durationPivotGlide);
        compare(panorama.scroller.contentX, panorama.scroller.contentWidth - panorama.width);
    }

    // Holds a jump part of its way along, so what the test does next happens during it whatever the machine's pace.
    function holdGlideUnderWay(panorama: var) {
        tryVerify(() => panorama.scroller.contentX > 0, 1000, "the glide is under way");
        verify(panorama.gliding);
        findChild(panorama, "glide").pause();
    }

    function test_another_key_during_a_jump_does_not_cut_it_off() {
        Prefs.motion = "on";
        const panorama = makePanorama(5, 100);
        panorama.forceActiveFocus();
        keyClick(Qt.Key_End);
        holdGlideUnderWay(panorama);
        keyClick(Qt.Key_A);
        verify(panorama.gliding, "a key that is no jump leaves the glide running");
        findChild(panorama, "glide").resume();
        tryCompare(panorama.scroller, "contentX", panorama.startOf(4), 2 * Tokens.durationPivotGlide);
        keyClick(Qt.Key_Home);
        tryVerify(() => panorama.scroller.contentX < panorama.startOf(4), 1000, "the glide is under way");
        const reading = panorama.currentIndex;
        keyClick(Qt.Key_Right);
        compare(panorama.currentIndex, Math.min(4, reading + 1), "the next one from the section the scroll has reached");
        tryCompare(panorama.scroller, "contentX", panorama.startOf(panorama.currentIndex), 2 * Tokens.durationPivotGlide);
    }

    function test_a_wheel_that_scrolls_a_section_leaves_a_jump_running() {
        Prefs.motion = "on";
        const panorama = makePanorama(5);
        settled(panorama);
        panorama.goTo(4, false, false);
        holdGlideUnderWay(panorama);
        const over = sectionAt(panorama, 0).x - panorama.scroller.contentX + 100;
        panorama.handleWheel(wheelEvent(30, {
            x: Math.max(60, over)
        }), 1000);
        verify(panorama.gliding);
        verify(!panorama.handleWheel(wheelEvent(30, {
            modifiers: Qt.ControlModifier
        }), 2000));
        verify(panorama.gliding, "Ctrl+wheel is not the panorama's either");
    }

    function test_a_wheel_during_a_jump_takes_the_panorama_over() {
        Prefs.motion = "on";
        const panorama = makePanorama(5, 100);
        panorama.goTo(4, false, false);
        holdGlideUnderWay(panorama);
        verify(panorama.gliding);
        panorama.handleWheel(wheelEvent(10), 1000);
        verify(!panorama.gliding);
    }

    function test_a_focused_item_beyond_the_edge_scrolls_into_view_with_the_inset_clear() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        makeWithControls(place);
        const panorama = place.panorama;
        const far = findChild(panorama, "control-4");
        far.forceActiveFocus();
        const at = far.mapToItem(panorama.scroller, 0, 0).x;
        verify(at >= Tokens.spaceXl - 1 && at + far.width <= panorama.width, `in sight, at ${at}`);
        findChild(panorama, "control-0").forceActiveFocus();
        compare(panorama.scroller.contentX, 10, "back by as little as it takes, the inset clear");
    }

    function test_a_focus_inside_a_section_already_in_sight_does_not_scroll() {
        Prefs.motion = "off";
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        makeWithControls(place);
        findChild(place.panorama, "control-1").forceActiveFocus();
        compare(place.panorama.scroller.contentX, 0);
    }

    function test_shift_wheel_moves_the_wide_facet_row_and_a_plain_wheel_does_not() {
        const place = createTemporaryObject(wideComponent, testCase);
        const row = findChild(place.facets, "row");
        verify(!row.handleWheel(wheelEvent(60), 0), "a vertical wheel is left to the facets");
        compare(row.scroller.contentX, 0);
        verify(row.handleWheel(wheelEvent(60, {
            modifiers: Qt.ShiftModifier
        }), 1000));
        compare(row.scroller.contentX, 60);
        verify(row.handleWheel(wheelEvent(-100, {
            modifiers: Qt.ShiftModifier
        }), 2000));
        compare(row.scroller.contentX, 0);
        verify(!row.handleWheel(wheelEvent(-100, {
            modifiers: Qt.ShiftModifier
        }), 3000), "at the start it falls through");
    }

    function test_the_wide_facet_row_takes_the_wheel_through_the_window_with_shift() {
        const place = createTemporaryObject(wideComponent, testCase);
        waitForRendering(place);
        mouseWheel(place.facets, 300, 200, 0, -120, Qt.NoButton, Qt.ShiftModifier);
        tryVerify(() => findChild(place.facets, "row").scroller.contentX > 0);
    }

    function test_a_hidden_section_takes_no_room_and_does_not_count() {
        const panorama = makePanorama(5, 100);
        verify(!panorama.fit);
        for (const k of [2, 3, 4])
            sectionAt(panorama, k).visible = false;
        verify(panorama.fit, "two sections fit");
        compare(panorama.scroller.contentWidth, panorama.width);
        compare(panorama.sectionItems().length, 2);
        sectionAt(panorama, 3).visible = true;
        compare(sectionAt(panorama, 3).x, Tokens.spaceXl + 2 * (sectionWidth + panorama.gap), "the third visible one follows the second");
        verify(sectionAt(panorama, 1).separated);
    }

    function test_the_facet_rows_section_width_reaches_its_places() {
        const place = createTemporaryObject(wideComponent, testCase);
        place.facets.sectionWidth = 400;
        compare(findChild(place.facets, "facet1").parent.width, 400);
        compare(findChild(place.facets, "facet1").parent.x, 400 + Tokens.spaceXl);
    }

    // A panorama that waits to be deleted can have lost what its bookkeeping stored: a stored list then reads undefined,
    // and its sections may be gone already, while a signal still asks for a layout.
    function test_a_layout_that_has_no_sections_in_sight_to_mark_never_reads_the_stored_ones_data() {
        return [
            { tag: "no sections", sections: 0, facetRow: false, shown: true },
            { tag: "a facet row", sections: 2, facetRow: true, shown: true },
            { tag: "a hidden panorama", sections: 2, facetRow: false, shown: false }
        ];
    }

    function test_a_layout_that_has_no_sections_in_sight_to_mark_never_reads_the_stored_ones(data) {
        const panorama = makePanorama(data.sections);
        panorama.facetRow = data.facetRow;
        panorama.visible = data.shown;
        findChild(panorama, "reading").inSight = undefined;
        panorama.relayout();
        verify(findChild(panorama, "reading").inSight === undefined, "the lost list stays as it was");
    }

    // Its sections may still be there as well, and one that changes its height asks for the layout.
    function test_a_panorama_that_lost_its_bookkeeping_lays_out_no_more() {
        const panorama = makePanorama(2);
        const section = panorama.sectionItems()[1];
        const x = section.x;
        findChild(panorama, "reading").wired = undefined;
        panorama.facetRow = true;
        panorama.relayout();
        compare(section.x, x);
    }

    // The strip steps aside (navigation.md:62–69).

    function makeWithStrip(count: int): var {
        const place = createTemporaryObject(stripAndPanoramaComponent, testCase);
        place.strip.level = "facet";
        for (let k = 0; k < count; k++)
            sectionComponent.createObject(place.panorama.sectionParent, {
                title: `section ${k}`,
                tall: 100
            });
        return place;
    }

    function test_the_strip_stands_only_while_a_section_reaches_out_of_the_window() {
        const place = makeWithStrip(2);
        verify(!place.strip.visible, "two sections show whole");
        sectionComponent.createObject(place.panorama.sectionParent, { title: "section 2", tall: 100 });
        verify(place.strip.visible, "a third reaches out");
        sectionAt(place.panorama, 2).visible = false;
        verify(!place.strip.visible);
        const full = Tokens.spaceXl + 2 * sectionWidth + Tokens.spaceXl;
        place.panorama.width = full - 10;
        verify(!place.strip.visible, "a smaller gap lets both show whole");
        place.panorama.width = full - Tokens.spaceXl;
        verify(place.strip.visible, "a narrower window cuts the second");
    }

    function test_a_strip_that_is_the_places_title_never_steps_aside() {
        const place = makeWithStrip(2);
        place.strip.level = "nav";
        verify(place.panorama.stripAside);
        verify(place.strip.visible);
    }

    function test_the_strip_s_own_room_does_not_turn_the_answer() {
        const place = makeWithStrip(0);
        const free = 600;
        const changes = createTemporaryObject(spyComponent, testCase, { target: place.strip, signalName: "visibleChanged" });
        place.panorama.height = Qt.binding(() => free - (place.strip.visible ? 60 : 0));
        place.panorama.freeHeight = free;
        // Each section fits 600 px and overflows 540.
        for (let k = 0; k < 2; k++)
            sectionComponent.createObject(place.panorama.sectionParent, { title: `section ${k}`, tall: 400 });
        tryVerify(() => sectionAt(place.panorama, 1).contentHeight > 540);
        verify(sectionAt(place.panorama, 1).contentHeight <= free);
        // The narrowest width at which both show whole, so a scrollbar's gutter would not fit.
        let width = 1400;
        while (place.panorama.showsWhole([sectionWidth, sectionWidth]) && width > 1000)
            place.panorama.width = --width;
        place.panorama.width = ++width;
        verify(!place.panorama.showsWhole([sectionWidth, sectionWidth + Geometry.scrollbarGutter]));
        tryVerify(() => !place.strip.visible);
        changes.clear();
        for (const step of [width - 200, width, width - 200, width]) {
            place.panorama.width = step;
            waitForRendering(place.panorama);
            compare(place.strip.visible, step !== width);
        }
        compare(changes.count, 4, "one change for each step");
    }

    function test_stacked_the_strip_stands_while_the_sections_reach_below_the_window() {
        const place = makeWithStrip(2);
        place.panorama.placeWidth = 700;
        place.panorama.width = 700;
        verify(!place.panorama.sideways);
        tryVerify(() => sectionAt(place.panorama, 1).height > 100);
        const tall = sectionAt(place.panorama, 1).y + sectionAt(place.panorama, 1).height;
        place.panorama.freeHeight = tall + 100;
        verify(!place.strip.visible);
        place.panorama.freeHeight = tall - 1;
        verify(place.strip.visible);
    }

    function test_a_panorama_that_is_away_keeps_its_strip_until_it_shows_again() {
        const place = makeWithStrip(3);
        verify(place.strip.visible);
        place.panorama.visible = false;
        sectionAt(place.panorama, 2).destroy();
        wait(0);
        verify(!place.panorama.stripAside);
        place.panorama.visible = true;
        tryVerify(() => place.panorama.stripAside);
    }

    function test_focus_on_the_strip_goes_to_the_panorama_as_the_strip_steps_aside() {
        const place = makeWithStrip(3);
        place.strip.forceActiveFocus();
        verify(place.strip.activeFocus);
        sectionAt(place.panorama, 2).visible = false;
        verify(place.panorama.activeFocus);
    }

    function test_without_the_strip_the_keys_go_from_section_to_section_and_put_the_focus_on_its_heading() {
        const place = makeWithStrip(2);
        place.panorama.forceActiveFocus();
        const steps = [[Qt.Key_Right, 1], [Qt.Key_Right, 1], [Qt.Key_Left, 0], [Qt.Key_End, 1], [Qt.Key_Home, 0]];
        for (const [key, section] of steps) {
            keyClick(key);
            verify(sectionAt(place.panorama, section).headingFocused, `section ${section}`);
            compare(place.panorama.currentIndex, section);
        }
    }

    function makeWholeFacets(): var {
        const place = createTemporaryObject(wideComponent, testCase);
        const facet = k => findChild(place.facets, `facet${k}`).parent;
        place.facets.width = facet(3).x + facet(3).width;
        return place;
    }

    function test_facets_that_all_show_whole_need_no_strip_and_the_row_takes_its_tab_stop_and_keys() {
        const place = makeWholeFacets();
        const row = findChild(place.facets, "row");
        verify(!place.strip.visible);
        verify(row.activeFocusOnTab);
        row.forceActiveFocus();
        verify(findChild(row, "rowRing").shown, "the row shows where the focus is");
        for (const [key, facet] of [[Qt.Key_Right, 1], [Qt.Key_End, 3], [Qt.Key_Left, 2], [Qt.Key_Home, 0]]) {
            keyClick(key);
            verify(findChild(place.facets, `facet${facet}`).parent.activeFocus, `facet ${facet}`);
            compare(place.strip.currentIndex, facet, "the one chosen when the row goes narrow");
        }
    }

    function test_focus_on_a_row_of_facets_goes_back_to_the_strip_when_the_strip_returns() {
        const place = makeWholeFacets();
        const row = findChild(place.facets, "row");
        row.forceActiveFocus();
        place.facets.width = 1400;
        verify(place.strip.visible && place.strip.activeFocus);
        verify(!row.activeFocusOnTab);
        place.facets.width = 1000;
        verify(!place.facets.wide && place.strip.visible, "narrow the strip is the only way to a facet");
    }

    // Contact sheets

    function test_contact_sheets_of_a_panorama_that_fits_and_one_that_overflows_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        Prefs.motion = "off";
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const sheet = createTemporaryObject(sheetComponent, testCase);
            waitForRendering(sheet);
            verify(findChild(sheet, "panorama-2").fit, "the upper one fits");
            verify(!findChild(sheet, "panorama-5").fit, "the lower one overflows");
            grabImage(sheet).save(`panorama-sheet-${theme}.png`);
            verify(sheet.height > 0, theme);
            sheet.destroy();
        }
    }
}
