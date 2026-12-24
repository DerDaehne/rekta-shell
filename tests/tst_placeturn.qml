pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets
import "Landing.js" as Landing

TestCase {
    id: testCase

    name: "PlaceTurn"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 2150
    height: 1130

    property Item scene: null
    property Item first: null
    property Item second: null
    property Item third: null
    property PlaceTurn turner: null

    SignalSpy {
        id: landedSpy

        target: testCase.turner
        signalName: "landed"
    }

    Component {
        id: sceneComponent

        // Three places and the turn between them: eight tiles under a title, a run's detail with buttons and a wide
        // tile, and the logs.
        Rectangle {
            width: 672
            height: 480
            color: Tokens.color.bg

            PlaceTurn {
                objectName: "turner"
            }

            Item {
                objectName: "first"
                anchors.fill: parent

                Column {
                    x: Tokens.spaceL
                    y: Tokens.spaceL
                    spacing: Tokens.spaceM

                    Title {
                        objectName: "title"
                        text: "builds"
                    }
                    Grid {
                        columns: 4
                        spacing: Tokens.spaceS

                        Repeater {
                            model: 8

                            delegate: Tile {
                                id: tile

                                required property int index

                                objectName: `tile${index}`
                                opens: true
                                status: ["", "success", "", "error", "", "", "warning", ""][index]

                                Kicker {
                                    text: `nightly ${tile.index + 1}`
                                }
                            }
                        }
                    }
                    Body {
                        objectName: "note"
                        text: "eight pipelines, two of them need you"
                    }
                }
                MouseArea {
                    objectName: "otherButtons"
                    x: 500
                    y: 300
                    width: 60
                    height: 60
                    acceptedButtons: Qt.RightButton | Qt.MiddleButton
                }
                Tile {
                    objectName: "away"
                    x: 4000
                }
                Body {
                    objectName: "hidden"
                    visible: false
                    text: "not shown"
                }
            }

            Item {
                objectName: "second"
                anchors.fill: parent
                visible: false

                Column {
                    x: Tokens.spaceL
                    y: Tokens.spaceL
                    spacing: Tokens.spaceM

                    Title {
                        objectName: "heading"
                        text: "nightly 2"
                    }
                    Body {
                        objectName: "result"
                        text: "ran 14 minutes, all 212 tests passed"
                    }
                    Row {
                        spacing: Tokens.spaceS

                        Button {
                            objectName: "rerun"
                            text: "run again"
                        }
                        Button {
                            objectName: "logsButton"
                            text: "logs"
                            variant: "quiet"
                        }
                    }
                    Tile {
                        objectName: "summary"
                        opens: true
                        columns: 2
                        status: "success"

                        TileMessage {
                            text: "every step green"
                        }
                    }
                }
            }

            Item {
                objectName: "third"
                anchors.fill: parent
                visible: false

                Title {
                    objectName: "logs"
                    x: Tokens.spaceL
                    y: Tokens.spaceL
                    text: "logs"
                }
                Progress {
                    objectName: "upload"
                    x: Tokens.spaceL
                    y: 120
                    width: 400
                    label: "uploading"
                    value: 0.4
                }
            }
        }
    }

    Component {
        id: sectionsComponent

        // A place that names no waves: its title, then six headings with a line each.
        Item {
            objectName: "sections"
            width: 672
            height: 480

            Column {
                Title {
                    text: "builds"
                }
                Repeater {
                    model: 6

                    delegate: Column {
                        id: section

                        required property int index

                        GroupHeading {
                            text: `group ${section.index}`
                        }
                        Body {
                            text: `line ${section.index}`
                        }
                    }
                }
            }
        }
    }

    Component {
        id: frameComponent

        // One moment of the turn: a scene of its own, held at that moment, with what it shows.
        Column {
            property alias label: caption.text

            spacing: Tokens.spaceXs

            Loader {
                sourceComponent: sceneComponent
            }
            Meta {
                id: caption
            }
        }
    }

    Component {
        id: sheetComponent

        // The frames of one turn, three to a row, on the current theme's ground.
        Rectangle {
            property alias frames: grid

            width: grid.width + 2 * Tokens.spaceL
            height: grid.height + 2 * Tokens.spaceL
            color: Tokens.color.bg

            Grid {
                id: grid

                x: Tokens.spaceL
                y: Tokens.spaceL
                columns: 3
                spacing: Tokens.spaceL
            }
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop|Unable to assign/);
        scene = createTemporaryObject(sceneComponent, testCase);
        turner = findChild(scene, "turner");
        first = findChild(scene, "first");
        second = findChild(scene, "second");
        third = findChild(scene, "third");
        landedSpy.clear();
        waitForRendering(scene);
    }

    function cleanup() {
        turner.finish();
        turner.paused = false;
        Prefs.motion = "system";
        Prefs.theme = "system";
    }

    // Untyped: qmllint stops without a word on members a typed Item lacks (a Tile's sink, say).
    function named(name: string): var {
        return findChild(scene, name);
    }

    function turnOf(turns: var, item: Item): var {
        return turns.find(turn => turn.part.item === item);
    }

    // The shift a moving part carries, or null when it rests.
    function translateOf(item: Item): var {
        return Array.from(item.transform).find(transform => (transform as Translate) !== null) ?? null;
    }

    function landing(share: real): real {
        return Landing.at(share, Tokens.easeLanding);
    }

    // Starts the turn from the first place to the second with its clock stopped, so each test sets the moment.
    function turnToSecond(options: var) {
        turner.go(first, second, options);
        turner.paused = true;
    }

    function test_a_tile_turns_as_one_part_and_a_layout_box_lets_its_children_turn_one_by_one() {
        turnToSecond();
        const parts = turner.leavingTurns.map(turn => turn.part.item);
        verify(parts.includes(named("title")));
        verify(parts.includes(named("note")));
        for (let i = 0; i < 8; i++)
            verify(parts.includes(named(`tile${i}`)), `tile${i}`);
        compare(parts.length, 10, "the title, the eight tiles and the note, not their column or grid nor what a tile holds");
        verify(!parts.includes(named("away")), "a part out of view stays where it is");
        verify(!parts.includes(named("hidden")));
    }

    function test_a_progress_bar_turns_as_one_part_its_track_and_fill_together() {
        first.visible = false;
        third.visible = true;
        turner.go(third, null);
        turner.paused = true;
        const progress = named("upload");
        const parts = turner.leavingTurns.map(turn => turn.part.item);
        verify(parts.includes(findChild(progress, "bar")));
        verify(!parts.includes(findChild(progress, "fill")));
    }

    function test_the_place_you_leave_goes_32_px_to_the_left_and_fades_every_part_at_once_in_150_ms() {
        turnToSecond();
        for (const turn of turner.leavingTurns)
            compare([turn.at, turn.duration, turn.fade], [0, 150, 150], turn.part.item.objectName);
        const tile = named("tile1");
        let before = [0, 1];
        for (let time = 0; time < 150; time += frame) {
            turner.elapsed = time;
            const now = [translateOf(tile).x, tile.opacity];
            const gone = Landing.at(time / 150, Tokens.easeOut);
            fuzzyCompare(now[0], -32 * gone, 0.5, `${time} ms`);
            fuzzyCompare(now[1], 1 - gone, 0.02, `${time} ms`);
            verify(now[0] <= before[0] && now[1] <= before[1], `${time} ms: ${now} after ${before}`);
            before = now;
        }
        compare(translateOf(tile).y, 0);
        verify(tile.layer.enabled, "fading as one");
    }

    function test_the_next_place_comes_32_px_from_the_right_in_600_ms_and_is_whole_after_250() {
        turnToSecond();
        turner.elapsed = 150;
        const tile = named("summary");
        const turn = turnOf(turner.arrivingTurns, tile);
        compare([turn.at, turn.duration, turn.fade], [150, 600, 250]);
        let before = [32, 0];
        for (let time = 0; time < 600; time += frame) {
            turner.elapsed = 150 + time;
            const now = [translateOf(tile).x, tile.opacity];
            fuzzyCompare(now[0], 32 * (1 - landing(time / 600)), 0.4, `${time} ms`);
            fuzzyCompare(now[1], landing(Math.min(1, time / 250)), 0.02, `${time} ms`);
            verify(now[0] <= before[0] && now[1] >= before[1], `${time} ms: ${now} after ${before}`);
            before = now;
        }
        verify(!tile.layer.enabled, "drawn as it is once whole");
        turner.elapsed = 750;
        compare(translateOf(tile), null, "let go as it lands");
    }

    function test_the_next_place_shows_when_the_last_part_has_gone() {
        turnToSecond();
        turner.elapsed = 149;
        verify(first.visible && !second.visible);
        turner.elapsed = 150;
        verify(!first.visible && second.visible);
        const tile = named("tile7");
        compare(translateOf(tile), null, "the parts of the place gone rest again, out of sight");
        compare(tile.opacity, 1);
        compare(named("summary").opacity, 0, "the next place's parts wait in their first pose");
    }

    function test_a_place_without_waves_comes_section_by_section_its_title_with_the_first_and_the_fourth_with_the_rest() {
        const place = createTemporaryObject(sectionsComponent, scene);
        turner.go(null, place);
        turner.paused = true;
        compare(turner.arrivingTurns.map(turn => [turn.part.item.text, turn.at]), [["builds", 0], ["group 0", 0], ["line 0", 0], ["group 1", 75], ["line 1", 75], ["group 2", 150], ["line 2", 150], ["group 3", 225], ["line 3", 225], ["group 4", 225], ["line 4", 225], ["group 5", 225], ["line 5", 225]]);
        turner.finish();
    }

    function test_right_to_left_both_ways_are_mirrored_data() {
        return [{ tag: "on", back: false, leaves: 32, arrives: -32 }, { tag: "back", back: true, leaves: -32, arrives: 32 }];
    }

    function test_right_to_left_both_ways_are_mirrored(data) {
        turner.mirrored = true;
        turnToSecond({ back: data.back });
        turner.elapsed = 149.9;
        fuzzyCompare(translateOf(named("tile0")).x, data.leaves, 0.5);
        turner.elapsed = 150;
        compare(translateOf(named("summary")).x, data.arrives);
    }

    function test_the_tiles_of_a_place_turned_in_arrive_turned_and_do_not_build_in_again() {
        turnToSecond();
        const summary = named("summary");
        turner.elapsed = turner.handOverAt;
        compare(summary.arrival, "turned");
        turner.elapsed = 5000;
        compare(summary.opacity, 1);
        summary.arrival = "arriving";
        compare(summary.opacity, 0, "let go, its opacity is its build-in's again");
    }

    function test_a_place_left_or_gone_back_to_stands_as_it_is_without_building_in() {
        const tile = named("tile0");
        tile.arrival = "arriving";
        turnToSecond();
        compare(tile.arrival, "", "the turn wins over the build-in");
        compare(findChild(tile, "buildIn").rise, 1, "it leaves from its end state");
        compare(findChild(tile, "buildIn").fade, 1, "it leaves from its end state");
        turner.elapsed = 5000;
        turner.go(second, first, {
            back: true
        });
        turner.finish();
        compare(tile.arrival, "", "the place comes back as it was left");
    }

    function test_the_pressed_tile_keeps_its_press_and_leaves_last_out_of_its_pressed_pose() {
        const tile = named("tile5");
        mousePress(tile, tile.width * 0.8, tile.height * 0.8);
        mouseRelease(tile, tile.width * 0.8, tile.height * 0.8);
        turnToSecond({
            pressed: tile
        });
        const turn = turnOf(turner.leavingTurns, tile);
        verify(turn.at >= 75 && turn.at <= 100, `a beat later, once it has sunk: ${turn.at}`);
        for (const other of turner.leavingTurns)
            verify(other === turn || other.at === 0);
        verify(tile.pressX > 0 && tile.pressY > 0, "where it was pressed");
        wait(Tokens.durationPress + Tokens.durationShort + 50);
        compare(tile.sink, 1, "still pressed when the press alone would have let go");
        turner.elapsed = turn.at;
        compare([translateOf(tile).x, tile.opacity], [0, 1], "it stands while the others go");
        verify(translateOf(named("tile0")).x < -10, "premise: they are on their way");
        turner.elapsed = turn.at + turn.duration / 2;
        verify(tile.sink > 0 && tile.sink < 1, "the press lets go on the way");
        verify(translateOf(tile).x < 0);
        verify(first.visible);
        turner.elapsed = turner.handOverAt;
        verify(!tile.pressed);
    }

    function test_a_tile_called_back_and_pressed_again_sinks_first_and_leaves_last_again_data() {
        return [{ tag: "the same tile", again: "tile5" }, { tag: "another tile", again: "tile2" }];
    }

    function test_a_tile_called_back_and_pressed_again_sinks_first_and_leaves_last_again(data) {
        const press = tile => {
            mousePress(tile, tile.width / 2, tile.height / 2);
            mouseRelease(tile, tile.width / 2, tile.height / 2);
            turnToSecond({ pressed: tile, waves: () => [[first], [second]].map(wave => wave.filter(place => place.visible)) });
        };
        press(named("tile5"));
        turner.elapsed = 60;
        turner.go(second, first, { back: true });
        turner.paused = true;
        turner.elapsed = 60;
        const tile = named(data.again);
        const stood = poseOf(tile);
        press(tile);
        const own = turnOf(turner.leavingTurns, tile);
        verify(own.at >= 75 && own.at <= 100, `${own.at} ms`);
        verify(turner.leavingTurns.length > 5 && turner.leavingTurns.every(turn => turn === own || turn.at === 0));
        turner.elapsed = own.at;
        verifyPose(tile, stood, "it stays where it stood until it goes");
        verify(tile.pressed);
        const others = turner.leavingTurns.filter(turn => turn !== own).map(turn => turn.at + turn.duration);
        verify(own.at + own.duration > Math.max(...others), "it is the last to have gone");
    }

    function test_a_tile_opened_without_a_press_sinks_in_its_centre_before_it_leaves() {
        first.visible = false;
        second.visible = true;
        const tile = named("summary");
        turner.go(second, third, {
            pressed: tile
        });
        turner.paused = true;
        compare(tile.pressX, 0);
        compare(tile.pressY, 0);
        verify(tile.pressed);
        const turn = turnOf(turner.leavingTurns, tile);
        fuzzyCompare(turn.at, Tokens.durationPress, 10);
        verify(turner.leavingTurns.every(other => other === turn || other.at < turn.at), "once it has sunk, after the others started");
    }

    function test_a_tile_pressed_a_moment_before_waits_only_for_the_rest_of_its_sink() {
        first.visible = false;
        second.visible = true;
        const tile = named("summary");
        mousePress(tile, tile.width / 2, tile.height / 2);
        wait(Tokens.durationPress / 2);
        const since = findChild(tile, "press").since;
        const sunkBefore = Date.now() - since;
        turner.go(second, third, {
            pressed: tile
        });
        const sunkAfter = Date.now() - since;
        turner.paused = true;
        mouseRelease(tile, tile.width / 2, tile.height / 2);
        const turn = turnOf(turner.leavingTurns, tile);
        verify(turn.at >= Math.max(75, Tokens.durationPress - sunkAfter), `${turn.at} ms`);
        verify(turn.at <= Math.max(75, Tokens.durationPress - sunkBefore), `${turn.at} ms`);
    }

    function test_a_tile_taken_away_before_it_has_sunk_whole_is_not_pressed_once_the_place_has_gone() {
        first.visible = false;
        second.visible = true;
        const tile = named("summary");
        const answer = findChild(tile, "press");
        mousePress(tile, tile.width / 2, tile.height / 2);
        mouseRelease(tile, tile.width / 2, tile.height / 2);
        verify(tile.pressed && answer.sink < 1, "let go amid the sink");
        turner.go(second, third, {
            pressed: tile
        });
        turner.paused = true;
        verify(tile.pressed, "the turn keeps it");
        // The first frame comes late: the turn takes the sink over on its way out.
        answer.sink = 0;
        turner.elapsed = 5000;
        tryVerify(() => !tile.pressed && answer.sink === 0, 5000);
    }

    function test_back_runs_the_other_way_round_each_part_starting_whole_and_at_rest() {
        turnToSecond();
        turner.elapsed = 5000;
        const summary = named("summary");
        turner.go(second, first, {
            back: true,
            pressed: summary
        });
        turner.paused = true;
        for (const turn of turner.leavingTurns) {
            compare(turn.part.item.opacity, 1, turn.part.item.objectName);
            compare(translateOf(turn.part.item).x, 0, turn.part.item.objectName);
        }
        verify(!summary.pressed, "going back, no tile opened the place");
        turner.elapsed = 149.9;
        fuzzyCompare(translateOf(named("rerun")).x, 32, 0.5, "to the right");
        turner.elapsed = 150;
        compare(translateOf(named("tile0")).x, -32, "from the left");
    }

    SignalSpy {
        id: pressSpy
    }

    Component {
        id: edgeButtonComponent

        Button {
            y: 400
            text: "at the edge"
        }
    }

    // A click on the middle of the item, counted by its own signal.
    function clicksOn(item: Item, signalName: string, button: int): int {
        pressSpy.target = item;
        pressSpy.signalName = signalName;
        pressSpy.clear();
        mouseClick(item, item.width / 2, item.height / 2, button);
        return pressSpy.count;
    }

    function test_a_part_of_the_place_leaving_takes_no_press_from_the_turn_s_first_moment_to_its_end() {
        turnToSecond();
        turner.elapsed = 30;
        compare(clicksOn(named("tile0"), "activated", Qt.LeftButton), 0, "a part that has started");
        compare(clicksOn(named("tile7"), "activated", Qt.LeftButton), 0, "a part that waits for its start");
        turner.elapsed = turner.handOverAt - 1;
        compare(clicksOn(named("tile0"), "activated", Qt.LeftButton), 0, "just before the hand-over");
    }

    function test_going_back_the_place_leaving_takes_no_press_either() {
        turnToSecond();
        turner.finish();
        turner.go(second, first, {
            back: true
        });
        turner.paused = true;
        turner.elapsed = 30;
        compare(clicksOn(named("rerun"), "clicked", Qt.LeftButton), 0);
        compare(clicksOn(named("summary"), "activated", Qt.LeftButton), 0);
    }

    function test_a_finger_tap_on_a_button_of_the_place_leaving_presses_nothing() {
        turnToSecond();
        turner.finish();
        turner.go(second, first, {
            back: true
        });
        turner.paused = true;
        turner.elapsed = 30;
        const button = named("rerun");
        pressSpy.target = button;
        pressSpy.signalName = "clicked";
        pressSpy.clear();
        const finger = touchEvent(button);
        finger.press(0, button, button.width / 2, button.height / 2);
        finger.commit();
        finger.release(0, button, button.width / 2, button.height / 2);
        finger.commit();
        compare(pressSpy.count, 0);
    }

    function test_a_part_gliding_beside_the_place_leaving_takes_no_press_and_no_hover_data() {
        return [
            { tag: "forward", back: false, mirrored: false, atRight: false },
            { tag: "back", back: true, mirrored: false, atRight: true },
            { tag: "forward, right to left", back: false, mirrored: true, atRight: true },
            { tag: "back, right to left", back: true, mirrored: true, atRight: false }
        ];
    }

    function test_a_part_gliding_beside_the_place_leaving_takes_no_press_and_no_hover(data) {
        scene.x = 2 * Tokens.arriveDistance;
        const button = createTemporaryObject(edgeButtonComponent, first);
        button.x = data.atRight ? first.width - button.width : 0;
        waitForRendering(scene);
        turner.mirrored = data.mirrored;
        turnToSecond({ back: data.back });
        turner.elapsed = 100;
        const beside = data.atRight ? first.width + 4 : -4;
        const y = button.y + button.height / 2;
        const inButton = button.mapFromItem(first, beside, y);
        verify(button.contains(inButton), `premise: the button stands beside the place: ${inButton.x}`);
        pressSpy.target = button;
        pressSpy.signalName = "clicked";
        pressSpy.clear();
        mouseMove(first, beside, y);
        verify(!button.hovered);
        mouseClick(first, beside, y);
        compare(pressSpy.count, 0);
    }

    function test_the_right_and_the_middle_button_press_nothing_in_the_place_leaving_either() {
        turnToSecond();
        turner.elapsed = 30;
        const area = named("otherButtons");
        compare(clicksOn(area, "pressed", Qt.RightButton), 0);
        compare(clicksOn(area, "pressed", Qt.MiddleButton), 0);
        turner.drop();
        compare(clicksOn(area, "pressed", Qt.RightButton), 1, "a place at rest takes them");
        compare(clicksOn(area, "pressed", Qt.MiddleButton), 1);
    }

    function test_a_part_of_the_place_leaving_is_not_hovered_but_the_pressed_tile_keeps_its_tint() {
        const tile = named("tile0");
        mouseMove(tile, tile.width / 2, tile.height / 2);
        verify(tile.hovered, "at rest");
        const pressed = named("tile1");
        mouseMove(pressed, pressed.width / 2, pressed.height / 2);
        verify(pressed.hovered);
        turner.go(first, second, {
            pressed: pressed
        });
        turner.paused = true;
        turner.elapsed = 30;
        mouseMove(named("tile2"), 10, 10);
        mouseMove(tile, tile.width / 2, tile.height / 2);
        verify(!tile.hovered, "a part leaving");
        verify(!findChild(tile, "tint").lit);
        mouseMove(pressed, pressed.width / 2, pressed.height / 2);
        verify(!pressed.hovered);
        verify(findChild(pressed, "tint").lit, "the pressed tile keeps its tint");
    }

    function test_a_part_of_the_place_arriving_takes_a_press_at_once() {
        turnToSecond();
        turner.elapsed = turner.handOverAt;
        verify(second.visible);
        compare(clicksOn(named("rerun"), "clicked", Qt.LeftButton), 1, "before its own turn has started");
        turner.elapsed = turner.handOverAt + 30;
        compare(clicksOn(named("summary"), "activated", Qt.LeftButton), 1);
    }

    function test_a_place_dropped_or_landed_takes_presses_again() {
        turnToSecond();
        turner.elapsed = 30;
        turner.paused = false;
        turner.drop();
        compare(clicksOn(named("tile0"), "activated", Qt.LeftButton), 1, "dropped at rest");
        turner.go(first, second);
        turner.finish();
        turner.go(second, first, {
            back: true
        });
        turner.finish();
        compare(clicksOn(named("tile1"), "activated", Qt.LeftButton), 1, "landed");
    }

    function test_a_turn_runs_on_its_own_clock_and_lands() {
        turner.go(first, second);
        verify(turner.running);
        tryCompare(landedSpy, "count", 1, 3000);
        verify(!turner.running);
        verify(!first.visible);
        verify(second.visible);
        compare(translateOf(named("summary")), null);
    }

    function test_a_frame_that_comes_late_still_lets_every_part_go() {
        turnToSecond();
        turner.elapsed = 5000;
        verify(!turner.running);
        compare(landedSpy.count, 1);
        verify(second.visible);
        compare(translateOf(named("summary")), null);
        compare(named("summary").opacity, 1);
    }

    function test_a_navigation_during_the_turn_finishes_it_and_goes_to_the_new_target() {
        turnToSecond();
        turner.elapsed = turner.handOverAt / 2;
        const tile = named("tile0");
        verify(translateOf(tile) !== null);
        turner.go(second, third);
        turner.paused = true;
        compare(landedSpy.count, 1, "the first turn ended");
        verify(!first.visible);
        compare(translateOf(tile), null);
        compare(tile.opacity, 1);
        verify(second.visible);
        verify(turnOf(turner.leavingTurns, named("rerun")), "the place it went to leaves now");
        turner.finish();
        verify(!turner.running);
        verify(!second.visible);
        verify(third.visible);
        compare(translateOf(named("rerun")), null);
        compare(translateOf(named("logs")), null);
    }

    // The pose of an item as it is drawn: {aside, lift, fade}.
    function poseOf(item: Item): var {
        return {
            aside: translateOf(item)?.x ?? 0,
            lift: translateOf(item)?.y ?? 0,
            fade: item.opacity
        };
    }

    function verifyPose(item: Item, pose: var, what: string) {
        const now = poseOf(item);
        for (const key of ["aside", "lift", "fade"])
            fuzzyCompare(now[key], pose[key], 1e-3, `${what}: ${item.objectName} ${key}`);
    }

    function test_a_place_called_back_as_it_leaves_turns_round_each_part_at_once_from_where_it_stands_in_the_share_left() {
        turnToSecond();
        turner.elapsed = 0.7 * turner.handOverAt;
        const items = turner.leavingTurns.map(turn => turn.part.item);
        const stood = new Map(items.map(item => [item, poseOf(item)]));
        verify(items.some(item => stood.get(item).aside < 0 && stood.get(item).fade < 1), "premise: some are on their way");
        turner.go(second, first, { back: true });
        turner.paused = true;
        verify(first.visible && !second.visible, "the place stays, the other never came");
        compare(turner.leavingTurns.length, 0);
        compare(turner.handOverAt, 0, "at once");
        turner.elapsed = 0;
        for (const item of items)
            verifyPose(item, stood.get(item), "without a jump");
        for (const turn of turner.arrivingTurns) {
            const pose = stood.get(turn.part.item);
            const away = Math.max(1 - pose.fade, Math.abs(pose.aside) / 32);
            compare(turn.at, 0);
            fuzzyCompare(turn.duration, away * 600, 1e-6, turn.part.item.objectName);
        }
        const turn = turner.arrivingTurns[0];
        turner.elapsed = 0.3 * turn.duration;
        const from = stood.get(turn.part.item).aside;
        fuzzyCompare(translateOf(turn.part.item).x, from * (1 - landing(0.3)), 0.4);
        turner.paused = false;
        tryVerify(() => !turner.running, 3000);
        for (const item of items)
            verifyPose(item, { aside: 0, lift: 0, fade: 1 }, "at rest");
    }

    function test_a_pressed_tile_called_back_as_it_turns_away_comes_up_from_where_the_turn_had_let_it() {
        first.visible = false;
        second.visible = true;
        const tile = named("summary");
        const answer = findChild(tile, "press");
        turner.go(second, third, {
            pressed: tile
        });
        turner.paused = true;
        tryVerify(() => answer.sink === 1, 5000);
        const turn = turnOf(turner.leavingTurns, tile);
        turner.elapsed = (turn.at + turner.handOverAt) / 2;
        const stood = answer.sink;
        verify(!turner.handedOver && stood > 0 && stood < 1, `premise: it is on its way up, at ${stood}`);
        const steps = [];
        answer.sinkChanged.connect(() => steps.push(answer.sink));
        turner.go(third, second, {
            back: true
        });
        verify(!tile.pressed);
        compare(answer.sink, stood, "without a jump");
        tryVerify(() => answer.sink === 0, 5000);
        verify(steps.every((step, index) => step <= (index > 0 ? steps[index - 1] : stood)), `it only comes up: ${steps}`);
    }

    function test_a_place_sent_away_as_it_arrives_turns_out_from_where_its_parts_stand() {
        turnToSecond();
        turner.elapsed = turner.handOverAt;
        turner.elapsed = turner.handOverAt + 40;
        const tile = named("summary");
        const pose = poseOf(tile);
        verify(pose.aside > 0 && pose.fade > 0 && pose.fade < 1, "premise: it is on its way in");
        turner.go(second, first, { back: true });
        turner.paused = true;
        turner.elapsed = 0;
        verifyPose(tile, pose, "without a jump");
        const turn = turnOf(turner.leavingTurns, tile);
        compare(turn.at, 0);
        fuzzyCompare(turn.duration, Math.max(100, 150 * pose.fade), 1e-3, "in the share of its time that is left");
        for (let time = 0; time < turner.handOverAt; time += frame) {
            turner.elapsed = time;
            verify(tile.opacity <= pose.fade + 1e-6 && translateOf(tile).x >= pose.aside - 1e-3, `at ${time} ms: it goes on its way out`);
        }
        turner.paused = false;
        tryVerify(() => !turner.running, 3000);
        verify(first.visible && !second.visible);
    }

    function test_a_navigation_to_a_third_place_does_not_turn_round() {
        turnToSecond();
        turner.elapsed = 0.7 * turner.handOverAt;
        turner.go(second, third);
        turner.paused = true;
        turner.elapsed = 0;
        verify(turner.leavingTurns.length > 0, "the place it went to leaves, whole");
        for (const turn of turner.leavingTurns)
            verifyPose(turn.part.item, { aside: 0, lift: 0, fade: 1 }, "from rest");
    }

    function test_a_part_lands_on_the_pixels_it_rests_on() {
        first.visible = false;
        second.visible = true;
        waitForRendering(scene);
        const atRest = grabImage(scene);
        second.visible = false;
        first.visible = true;
        turnToSecond();
        turner.elapsed = turner.handOverAt;
        const end = Math.max(...turner.arrivingTurns.map(turn => turn.at + turn.duration));
        turner.elapsed = turner.handOverAt + 200;
        const onItsWay = grabImage(scene);
        turner.elapsed = end;
        verify(!turner.running, "every part let go as it landed");
        const landed = grabImage(scene);
        wait(100);
        const later = grabImage(scene);
        verify(!onItsWay.equals(landed), "premise: on its way it stands elsewhere");
        verify(landed.equals(later), "nothing shifts, sharpens or settles after it lands");
        verify(landed.equals(atRest), "it lands on the pixels it rests on");
    }

    function test_under_reduced_motion_the_next_place_stands_at_once() {
        Prefs.motion = "off";
        const tile = named("tile0");
        turner.go(first, second, {
            pressed: tile
        });
        verify(!turner.running);
        verify(!first.visible);
        verify(second.visible);
        compare(landedSpy.count, 1);
        verify(!tile.pressed);
        compare(translateOf(named("summary")), null);
        compare(named("summary").opacity, 1);
    }

    readonly property real frame: 1000 / 240

    // The second place called up, in four waves, its clock stopped at its start.
    function wavesOfSecond(place: Item): var {
        return [[named("heading")], [named("result"), named("away")], [named("rerun"), named("logsButton")], [named("summary")]];
    }

    function calledUp(options: var): var {
        return Object.assign({
            waves: wavesOfSecond,
            arrives: Qt.vector2d(0, 32),
            leaves: Qt.vector2d(0, 16)
        }, options);
    }

    function riseSecond() {
        turner.go(null, second, calledUp({}));
        turner.paused = true;
    }

    function test_a_place_called_up_comes_in_its_waves_75_ms_apart() {
        riseSecond();
        compare(turner.arrivingTurns.map(turn => [turn.part.item.objectName || "summary", turn.at, turn.duration, turn.fade]), [["heading", 0, 600, 250], ["result", 75, 600, 250], ["rerun", 150, 600, 250], ["logsButton", 150, 600, 250], ["summary", 225, 600, 250]]);
        for (const name of ["heading", "result", "rerun", "summary"]) {
            compare(translateOf(named(name)).y, 32, name);
            compare(named(name).opacity, 0, name);
        }
    }

    function test_a_part_of_a_place_called_up_comes_and_goes_with_no_overshoot_frame_by_frame() {
        riseSecond();
        const heading = named("heading");
        let before = [32, 0];
        for (let time = 0; time < 600; time += frame) {
            turner.elapsed = time;
            const lift = 32 * (1 - landing(time / 600));
            const now = [translateOf(heading).y, heading.opacity];
            fuzzyCompare(now[0], lift, 0.4, `${time} ms`);
            fuzzyCompare(now[1], landing(Math.min(1, time / 250)), 0.02, `${time} ms`);
            verify(now[0] <= before[0] && now[0] >= 0 && now[1] >= before[1] && now[1] <= 1, `${time} ms: ${now} after ${before}`);
            before = now;
        }
        turner.elapsed = 600;
        compare(translateOf(heading), null, "let go as it landed");
        compare(heading.layer.enabled, false);
        verify(translateOf(named("summary")) !== null, "the last wave still moves");
    }

    function test_a_place_called_up_leaves_at_once_and_is_gone_after_150_ms_the_next_place_only_then() {
        first.visible = false;
        second.visible = true;
        turner.go(second, first, calledUp({ waves: place => place === second ? wavesOfSecond(place) : [[named("tile0")]] }));
        turner.paused = true;
        for (const turn of turner.leavingTurns)
            compare([turn.at, turn.duration], [0, 150], turn.part.item.objectName);
        turner.elapsed = 149;
        verify(second.visible && !first.visible);
        fuzzyCompare(translateOf(named("heading")).y, 16, 0.5);
        turner.elapsed = 150;
        verify(!second.visible && first.visible);
        compare(turner.arrivingTurns[0].at, 150);
    }

    function test_sent_away_farther_out_than_it_leaves_to_a_part_stays_there_and_only_fades() {
        riseSecond();
        turner.elapsed = 20;
        const heading = named("heading");
        const stood = [translateOf(heading).y, heading.opacity];
        verify(stood[0] > 16 && stood[1] > 0, `premise: ${stood}`);
        turner.go(second, null, calledUp({ back: true }));
        turner.paused = true;
        turner.elapsed = 0;
        compare([translateOf(heading).y, heading.opacity], stood);
        turner.elapsed = 0.8 * turner.handOverAt;
        compare(translateOf(heading).y, stood[0]);
        verify(heading.opacity < stood[1]);
    }

    function test_a_place_called_back_as_it_leaves_comes_again_as_one_in_the_share_of_its_time_that_is_left() {
        second.visible = true;
        turner.go(second, null, calledUp({ back: true }));
        turner.paused = true;
        turner.elapsed = 75;
        const summary = named("summary");
        const stood = [translateOf(summary).y, summary.opacity];
        turner.go(null, second, calledUp({}));
        turner.paused = true;
        turner.elapsed = 0;
        compare([translateOf(summary).y, summary.opacity], stood);
        verify(turner.arrivingTurns.every(turn => turn.at === 0), "no wave waits");
        const own = turnOf(turner.arrivingTurns, summary);
        fuzzyCompare(own.duration, 600 * Math.max(1 - stood[1], stood[0] / 32), 1e-3);
        fuzzyCompare(own.fade, Math.max(100, 250 * (1 - stood[1])), 1e-3);
    }

    function test_a_place_that_rose_gives_its_tiles_no_second_build_in() {
        riseSecond();
        compare(named("summary").arrival, "turned");
        turner.finish();
        compare(named("summary").arrival, "turned");
        compare(translateOf(named("summary")), null);
    }

    function test_a_rise_held_for_a_finger_stands_on_the_plan_at_any_moment_and_returns_to_its_first_pose() {
        turner.go(null, second, calledUp({}));
        turner.paused = true;
        turner.keepsLanded = true;
        const turns = turner.arrivingTurns;
        const end = Math.max(...turns.map(turn => turn.at + turn.duration));
        turner.elapsed = end;
        compare(turner.turning.length, turns.length, "landed, every part is still held");
        for (const turn of turns) {
            compare(translateOf(turn.part.item).y, 0, turn.part.item.objectName);
            compare(turn.part.item.opacity, 1);
        }
        turner.elapsed = 0;
        for (const turn of turns) {
            compare(translateOf(turn.part.item).y, Tokens.arriveDistance, turn.part.item.objectName);
            compare(turn.part.item.opacity, 0);
        }
        turner.drop();
        for (const turn of turns)
            compare(translateOf(turn.part.item), null, turn.part.item.objectName);
    }

    function test_under_reduced_motion_a_rising_place_stands_at_once_whole_and_still() {
        Prefs.motion = "off";
        turner.go(null, second, calledUp({}));
        verify(!turner.running);
        verify(second.visible);
        compare(landedSpy.count, 1);
        for (const name of ["heading", "result", "rerun", "summary"]) {
            compare(translateOf(named(name)), null, name);
            compare(named(name).opacity, 1, name);
        }
    }

    function test_a_turn_that_keeps_its_landed_parts_can_be_set_back_from_its_end_and_the_next_turn_lets_them_go() {
        turner.go(null, second);
        turner.paused = true;
        turner.keepsLanded = true;
        const turns = turner.arrivingTurns;
        const end = Math.max(...turns.map(turn => turn.at + turn.duration));
        turner.elapsed = end;
        compare(turner.turning.length, turns.length, "landed, every part is still held");
        compare(landedSpy.count, 0);
        const first = turns[0];
        turner.elapsed = first.at + first.duration / 2;
        const aside = translateOf(first.part.item).x;
        verify(aside > 0 && aside < 32, `${aside}`);
        turner.go(second, null);
        landedSpy.clear();
        verify(!turner.keepsLanded, "a new turn keeps nothing unless told");
        turner.elapsed = turner.handOverAt;
        compare(landedSpy.count, 1, "with nothing to arrive at it lands at the hand-over");
    }

    function test_a_held_turn_keeps_the_place_leaving_past_the_hand_over_its_parts_set_back_whole_and_dropped_at_rest() {
        turner.go(first, null, {
            back: true
        });
        turner.paused = true;
        turner.keepsLanded = true;
        const tile = named("tile0");
        turner.elapsed = Math.max(...turner.leavingTurns.map(turn => turn.at + turn.duration));
        verify(first.visible, "no hand-over while held");
        compare(tile.opacity, 0, "gone at its end");
        compare(landedSpy.count, 0);
        turner.elapsed = 0;
        compare(tile.opacity, 1, "whole again before its fade");
        compare(translateOf(tile).x, 0);
        turner.drop();
        verify(!turner.running);
        verify(first.visible);
        compare(translateOf(tile), null, "let go");
        compare(tile.opacity, 1);
    }

    function test_a_paused_turn_shows_whatever_moment_its_elapsed_time_names_earlier_ones_too() {
        turnToSecond();
        const tile = named("tile0");
        const turn = turnOf(turner.leavingTurns, tile);
        turner.elapsed = turn.at + turn.duration * 0.6;
        const later = translateOf(tile).x;
        turner.elapsed = turn.at + turn.duration * 0.3;
        verify(translateOf(tile).x > later, "back to a smaller shift");
        turner.elapsed = 0;
        compare(translateOf(tile).x, 0);
        compare(tile.opacity, 1);
        verify(first.visible);
    }

    // Starts the turn of one frame's own scene, its clock stopped.
    function startFrameTurn(frame: Item): var {
        const frameTurner = findChild(frame, "turner");
        frameTurner.go(findChild(frame, "first"), findChild(frame, "second"), {
            pressed: findChild(frame, "tile5")
        });
        frameTurner.paused = true;
        return frameTurner;
    }

    function test_contact_sheet_of_a_turn_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        scene.visible = false;
        const labels = ["a tile pressed", "leaving, halfway", "leaving, the pressed tile last", "arriving, a quarter in", "arriving, halfway", "landed"];
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const sheet = createTemporaryObject(sheetComponent, testCase);
            const shots = labels.map(label => createTemporaryObject(frameComponent, sheet.frames, {
                    label: label
                }));
            waitForRendering(sheet);
            const turners = shots.map(shot => startFrameTurn(shot));
            wait(Tokens.durationPress + 20);
            const handOver = turners[0].handOverAt;
            turners[1].elapsed = handOver / 2;
            turners[2].elapsed = handOver * 0.85;
            for (const frameTurner of turners.slice(3))
                frameTurner.elapsed = handOver;
            const end = Math.max(...turners[3].arrivingTurns.map(turn => turn.at + turn.duration));
            turners[3].elapsed = handOver + (end - handOver) / 4;
            turners[4].elapsed = handOver + (end - handOver) / 2;
            turners[5].elapsed = end;
            grabImage(sheet).save(`placeturn-sheet-${theme}.png`);
            verify(!turners[5].running, theme);
            for (const frameTurner of turners)
                frameTurner.finish();
            sheet.destroy();
        }
    }
}
