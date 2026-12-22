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
        id: clippedComponent

        // A place away from the window's corner: two tiles laid out in a box inside a box that clips them, its edge at
        // 100, 80 on the screen, and a tile beside it, under the place's own edge at 40, 30.
        Rectangle {
            width: 672
            height: 480
            color: Tokens.color.bg

            PlaceTurn {
                objectName: "turner"
            }

            Item {
                objectName: "place"
                x: 40
                y: 30
                width: 632
                height: 450

                Item {
                    x: 60
                    y: 50
                    width: 400
                    height: 250
                    clip: true

                    Item {
                        x: 20
                        width: 380
                        height: 250

                        Tile {
                            objectName: "flush"
                        }
                        Tile {
                            objectName: "lower"
                            x: 180
                            y: 40
                        }
                    }
                }
                Tile {
                    objectName: "beside"
                    x: 480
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

    // The rotation a turning part carries, or null when it rests.
    function rotationOf(item: Item): var {
        return Array.from(item.transform).find(transform => (transform as Rotation) !== null) ?? null;
    }

    // The lift a rising part carries, or null when it rests.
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

    function startOf(heft: real): real {
        return (heft - Tokens.heftMin) * Tokens.heftSpread * Tokens.durationStagger;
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

    function test_a_part_turns_about_the_leading_edge_of_the_box_that_clips_it_wherever_its_place_lies() {
        const clipped = createTemporaryObject(clippedComponent, testCase);
        const clippedTurner = findChild(clipped, "turner");
        clippedTurner.go(findChild(clipped, "place"), null);
        clippedTurner.paused = true;
        // The edge's x and the part's top against the edge's y, from the part's top left, and the reach of its row.
        const expected = [["flush", -20, 0, 20 + Tokens.tileUnit], ["lower", -200, Tokens.tileUnit / 2, 200 + Tokens.tileUnit], ["beside", -480, 0, 480 + Tokens.tileUnit]];
        for (const [name, x, y, reach] of expected) {
            const rotation = rotationOf(findChild(clipped, name));
            compare(rotation.origin.x, x, name);
            compare(rotation.origin.y, y, name);
            fuzzyCompare(rotation.distanceToPlane, Tokens.turnstilePerspective + Tokens.turnstileReach * reach, 1e-9);
        }
        clippedTurner.finish();
    }

    function test_each_part_starts_and_lasts_by_its_heft_leaving_and_arriving() {
        turnToSecond();
        const title = named("title");
        const titleTurn = turnOf(turner.leavingTurns, title);
        const titleHeft = Turnstile.heft(title.width, title.height);
        fuzzyCompare(titleTurn.at, startOf(titleHeft), 1e-9);
        fuzzyCompare(titleTurn.duration, Tokens.durationShort * titleHeft, 1e-9);
        const tile = named("tile0");
        const tileTurn = turnOf(turner.leavingTurns, tile);
        const tileHeft = Turnstile.heft(tile.width, tile.height);
        fuzzyCompare(tileTurn.at, startOf(tileHeft), 1e-9);
        fuzzyCompare(tileTurn.duration, Tokens.durationShort * tileHeft, 1e-9);

        turner.elapsed = turner.handOverAt;
        const summary = named("summary");
        const summaryTurn = turnOf(turner.arrivingTurns, summary);
        const summaryHeft = Turnstile.heft(summary.width, summary.height);
        fuzzyCompare(summaryTurn.at, turner.handOverAt + startOf(summaryHeft), 1e-9);
        fuzzyCompare(summaryTurn.duration, Tokens.durationModerate * summaryHeft, 1e-9);
    }

    function test_tiles_of_one_heft_follow_in_reading_order_half_a_stagger_apart_six_steps_at_most() {
        turnToSecond();
        const tiles = turner.leavingTurns.filter(turn => turn.part.item.objectName.startsWith("tile"));
        compare(tiles.map(turn => turn.part.item.objectName), ["tile0", "tile1", "tile2", "tile3", "tile4", "tile5", "tile6", "tile7"]);
        const tileHeft = Turnstile.heft(tiles[0].part.width, tiles[0].part.height);
        for (let i = 0; i < tiles.length; i++) {
            const byOrder = Math.min(i, Geometry.sameHeftSteps) * Geometry.sameHeftStagger * Tokens.durationStagger;
            fuzzyCompare(tiles[i].at, startOf(tileHeft) + byOrder, 1e-9);
        }
    }

    function test_a_leaving_part_swings_sixty_degrees_toward_the_viewer_whole_for_its_first_forty_percent() {
        turnToSecond();
        const tile = named("tile1");
        const turn = turnOf(turner.leavingTurns, tile);
        const rotation = rotationOf(tile);
        compare(rotation.origin.x, -tile.parent.mapToItem(first, tile.x, tile.y).x, "around the place's leading edge");
        compare(rotation.distanceToPlane, turn.perspective);
        turner.elapsed = turn.at;
        compare(rotation.angle, 0);
        compare(tile.opacity, 1);
        turner.elapsed = turn.at + Tokens.turnOutWhole * turn.duration;
        verify(rotation.angle < 0, "toward the viewer");
        compare(tile.opacity, 1);
        verify(!tile.layer.enabled, "drawn as it is while whole");
        turner.elapsed = turn.at + Tokens.turnOutWhole * turn.duration + 2;
        verify(tile.opacity < 1);
        // cubic-bezier(0.35, 0, 0.65, 0.6) is symmetric in time: halfway it has come 0.35 of its way, gathering speed.
        turner.elapsed = turn.at + turn.duration / 2;
        fuzzyCompare(rotation.angle, -0.35 * Tokens.turnstileOutAngle, 0.05);
        verify(tile.opacity > 0 && tile.opacity < 1);
        verify(tile.layer.enabled, "fading as one");
        // The fade runs the same curve over the rest of the time: halfway through it, it has come 0.35 of its way.
        turner.elapsed = turn.at + (Tokens.turnOutWhole + (1 - Tokens.turnOutWhole) / 2) * turn.duration;
        fuzzyCompare(tile.opacity, 1 - 0.35, 0.02);
        turner.elapsed = turn.at + turn.duration;
        verify(turner.elapsed < turner.handOverAt);
        compare(rotation.angle, -Tokens.turnstileOutAngle);
        compare(tile.opacity, 0);
    }

    function test_an_arriving_part_swings_in_from_seventy_degrees_on_the_other_side_whole_after_its_first_share() {
        turnToSecond();
        turner.elapsed = turner.handOverAt;
        const tile = named("summary");
        const turn = turnOf(turner.arrivingTurns, tile);
        const rotation = rotationOf(tile);
        turner.elapsed = turn.at;
        compare(rotation.angle, Tokens.turnstileInAngle);
        compare(tile.opacity, 0);
        turner.elapsed = turn.at + 0.2 * turn.duration;
        verify(tile.opacity > 0 && tile.opacity < 1);
        verify(tile.layer.enabled, "fading as one");
        // The fade runs the same curve over its share of the time: 0.83 of its way at 0.4325 of it.
        turner.elapsed = turn.at + 0.4325 * Tokens.turnInWhole * turn.duration;
        fuzzyCompare(tile.opacity, 0.83, 0.03);
        // The animation clock counts whole milliseconds.
        turner.elapsed = turn.at + Tokens.turnInWhole * turn.duration - 2;
        verify(tile.opacity < 1);
        turner.elapsed = turn.at + Tokens.turnInWhole * turn.duration + 1;
        compare(tile.opacity, 1);
        verify(!tile.layer.enabled, "drawn as it is once whole");
        // cubic-bezier(0.22, 0.9, 0.6, 0.98) has come 0.83 of its way at 0.4325 of its time: quick at first.
        turner.elapsed = turn.at + 0.4325 * turn.duration;
        fuzzyCompare(rotation.angle, Tokens.turnstileInAngle * (1 - 0.83), 0.2);
        turner.elapsed = turn.at + turn.duration;
        compare(rotationOf(tile), null, "let go as it lands");
        compare(tile.opacity, 1);
    }

    function test_the_next_place_shows_when_the_last_leaving_part_is_three_quarters_through() {
        turnToSecond();
        const handOver = Math.max(...turner.leavingTurns.map(turn => turn.at + Tokens.turnOverlap * turn.duration));
        compare(turner.handOverAt, handOver);
        turner.elapsed = handOver - 1;
        verify(first.visible);
        verify(!second.visible);
        turner.elapsed = handOver;
        verify(!first.visible);
        verify(second.visible);
        const tile = named("tile7");
        compare(rotationOf(tile), null, "the parts of the place gone rest again, out of sight");
        compare(tile.opacity, 1);
        for (const turn of turner.arrivingTurns)
            verify(turn.at >= handOver);
        compare(named("summary").opacity, 0, "the next place's parts wait in their first pose");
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

    function test_the_pressed_tile_keeps_its_press_and_turns_last_from_its_pressed_pose() {
        const tile = named("tile5");
        mousePress(tile, tile.width * 0.8, tile.height * 0.8);
        mouseRelease(tile, tile.width * 0.8, tile.height * 0.8);
        turnToSecond({
            pressed: tile
        });
        const turn = turnOf(turner.leavingTurns, tile);
        compare(turner.leavingTurns[turner.leavingTurns.length - 1], turn, "it goes last");
        for (const other of turner.leavingTurns)
            verify(other.at <= turn.at);
        const reach = tile.parent.mapToItem(first, tile.x, tile.y).x + tile.width;
        fuzzyCompare(turn.perspective, Tokens.turnstilePerspective + Tokens.turnstileReach * reach, 1e-9);
        verify(tile.pressX > 0 && tile.pressY > 0, "where it was pressed");
        wait(Tokens.durationPress + Tokens.durationShort + 50);
        compare(tile.sink, 1, "still pressed when the press alone would have let go");
        turner.elapsed = turn.at + turn.duration / 2;
        verify(tile.sink > 0 && tile.sink < 1, "the press lets go along the turn");
        verify(rotationOf(tile).angle < 0);
        turner.elapsed = turner.handOverAt;
        verify(!tile.pressed);
    }

    function test_a_tile_opened_without_a_press_sinks_in_its_centre_before_it_turns() {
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
        const lastOther = Math.max(...turner.leavingTurns.filter(other => other !== turn).map(other => other.at));
        verify(turn.at >= Math.max(lastOther, Tokens.durationPress - sunkAfter), `${turn.at} ms`);
        verify(turn.at <= Math.max(lastOther, Tokens.durationPress - sunkBefore), `${turn.at} ms`);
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
            compare(rotationOf(turn.part.item).angle, 0, turn.part.item.objectName);
        }
        verify(!summary.pressed, "going back, no tile opened the place");
        const button = named("rerun");
        const turn = turnOf(turner.leavingTurns, button);
        turner.elapsed = turn.at + turn.duration;
        compare(rotationOf(button).angle, Tokens.turnstileOutAngle, "away from the viewer");
        turner.elapsed = turner.handOverAt;
        const tile = named("tile0");
        turner.elapsed = turnOf(turner.arrivingTurns, tile).at;
        compare(rotationOf(tile).angle, -Tokens.turnstileInAngle);
    }

    SignalSpy {
        id: pressSpy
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
        compare(rotationOf(named("summary")), null);
    }

    function test_a_frame_that_comes_late_still_lets_every_part_go() {
        turnToSecond();
        turner.elapsed = 5000;
        verify(!turner.running);
        compare(landedSpy.count, 1);
        verify(second.visible);
        compare(rotationOf(named("summary")), null);
        compare(named("summary").opacity, 1);
    }

    function test_a_navigation_during_the_turn_finishes_it_and_goes_to_the_new_target() {
        turnToSecond();
        turner.elapsed = turner.handOverAt / 2;
        const tile = named("tile0");
        verify(rotationOf(tile) !== null);
        turner.go(second, third);
        turner.paused = true;
        compare(landedSpy.count, 1, "the first turn ended");
        verify(!first.visible);
        compare(rotationOf(tile), null);
        compare(tile.opacity, 1);
        verify(second.visible);
        verify(turnOf(turner.leavingTurns, named("rerun")), "the place it went to leaves now");
        turner.finish();
        verify(!turner.running);
        verify(!second.visible);
        verify(third.visible);
        compare(rotationOf(named("rerun")), null);
        compare(rotationOf(named("logs")), null);
    }

    // The pose of an item as it is drawn: {angle, lift, fade}.
    function poseOf(item: Item): var {
        return {
            angle: rotationOf(item)?.angle ?? 0,
            lift: translateOf(item)?.y ?? 0,
            fade: item.opacity
        };
    }

    function verifyPose(item: Item, pose: var, what: string) {
        const now = poseOf(item);
        for (const key of ["angle", "lift", "fade"])
            fuzzyCompare(now[key], pose[key], 1e-3, `${what}: ${item.objectName} ${key}`);
    }

    function test_a_place_called_back_as_it_leaves_turns_round_each_part_at_once_from_where_it_stands_in_the_share_left() {
        turnToSecond();
        turner.elapsed = 0.7 * turner.handOverAt;
        const items = turner.leavingTurns.map(turn => turn.part.item);
        const stood = new Map(items.map(item => [item, poseOf(item)]));
        verify(items.some(item => stood.get(item).angle !== 0 && stood.get(item).fade < 1), "premise: some are on their way");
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
            const whole = Tokens.durationModerate * Turnstile.heft(turn.part.width, turn.part.height);
            const away = Math.max(1 - pose.fade, Math.abs(pose.angle) / Tokens.turnstileOutAngle);
            compare(turn.at, 0);
            fuzzyCompare(turn.duration, Math.max(Tokens.durationPress, away * whole), 1e-6, turn.part.item.objectName);
        }
        const faded = turner.arrivingTurns.filter(turn => stood.get(turn.part.item).fade < 1);
        verify(faded.length > 0, "premise");
        const soonest = faded.reduce((a, b) => a.duration <= b.duration ? a : b);
        turner.elapsed = 0.3 * soonest.duration;
        const from = stood.get(soonest.part.item).fade;
        fuzzyCompare(soonest.part.item.opacity, from + (1 - from) * Landing.at(0.3, Tokens.easeTurnIn), 1e-3, "it comes back over all of its time, not a share");
        turner.paused = false;
        tryVerify(() => !turner.running, 3000);
        for (const item of items)
            verifyPose(item, { angle: 0, lift: 0, fade: 1 }, "at rest");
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
        // The pressed tile turns last, partly after the next place has come: the call back lies before that.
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
        turner.elapsed = turner.handOverAt + 0.3 * Tokens.durationModerate;
        const tile = named("summary");
        const pose = poseOf(tile);
        verify(pose.angle !== 0, "premise: it is on its way in");
        turner.go(second, first, { back: true });
        turner.paused = true;
        turner.elapsed = 0;
        verifyPose(tile, pose, "without a jump");
        const turn = turnOf(turner.leavingTurns, tile);
        compare(turn.at, 0);
        verify(turn.duration < Tokens.durationShort * Turnstile.heft(turn.part.width, turn.part.height), "in less than its whole time");
        for (let time = 0; time < turner.handOverAt; time += frame) {
            turner.elapsed = time;
            verify(tile.opacity <= pose.fade + 1e-6, `at ${time} ms: it only fades`);
        }
        turner.paused = false;
        tryVerify(() => !turner.running, 3000);
        verify(first.visible && !second.visible);
    }

    function test_a_place_sent_away_as_it_rises_turns_out_keeping_the_way_it_still_had_to_rise() {
        riseSecond({ title: named("heading") });
        const heading = named("heading");
        turner.elapsed = turner.handOverAt + 40;
        const pose = poseOf(heading);
        verify(pose.lift > 1 && pose.fade > 0.1 && pose.fade < 1, `premise: ${pose.lift} ${pose.fade}`);
        turner.go(second, null, { back: true, tempo: 0.5 });
        turner.paused = true;
        turner.elapsed = 0;
        verifyPose(heading, pose, "without a jump");
        turner.elapsed = 0.5 * turnOf(turner.leavingTurns, heading).duration;
        compare(poseOf(heading).lift, pose.lift, "it neither falls nor rises on");
        verify(heading.opacity < pose.fade, "it fades from the first frame");
        verify(rotationOf(heading).angle !== 0, "and turns out");
        turner.finish();
        verifyPose(heading, { angle: 0, lift: 0, fade: 1 }, "let go");
    }

    function test_a_rising_part_turned_round_twice_takes_the_share_left_of_its_rise_then_of_its_fade_and_the_next_turn_its_whole_time() {
        riseSecond({ title: named("heading"), tempo: 1 });
        const heading = named("heading");
        turner.elapsed = turner.handOverAt;
        const rise = turnOf(turner.arrivingTurns, heading);
        const wholeRise = rise.duration;
        const wholeOut = Tokens.durationShort * Turnstile.heft(rise.part.width, rise.part.height);
        turner.elapsed = rise.at + 0.15 * wholeRise;
        const rising = poseOf(heading);
        verify(rising.lift / Tokens.arriveDistance > 1 - rising.fade, "premise: the rise is behind the fade");
        turner.go(second, null, { back: true });
        turner.paused = true;
        const out = turnOf(turner.leavingTurns, heading);
        fuzzyCompare(out.duration, TurnRound.timeFor(wholeOut, 1 - rising.lift / Tokens.arriveDistance), 1e-6);
        turner.elapsed = 0.7 * out.duration;
        const leaving = poseOf(heading);
        verify(1 - leaving.fade > leaving.lift / Tokens.arriveDistance, "premise: now the fade is");
        turner.go(null, second, { rise: true, title: heading });
        turner.paused = true;
        fuzzyCompare(turnOf(turner.arrivingTurns, heading).duration, TurnRound.timeFor(wholeRise, 1 - leaving.fade), 1e-6);
        turner.finish();
        turner.go(second, null, { back: true });
        turner.paused = true;
        turner.elapsed = 0;
        verifyPose(heading, { angle: 0, lift: 0, fade: 1 }, "from rest");
        fuzzyCompare(turnOf(turner.leavingTurns, heading).duration, wholeOut, 1e-6);
    }

    function test_a_place_called_back_to_rise_swings_back_about_the_edge_it_was_turning_out_about() {
        first.visible = false;
        second.visible = true;
        turner.go(second, null, { back: true, tempo: 0.5 });
        turner.paused = true;
        turner.elapsed = 0.8 * turner.handOverAt;
        const tile = turner.leavingTurns.map(turn => turn.part.item).find(item => poseOf(item).angle !== 0 && item.opacity > 0);
        verify(tile, "premise: one is on its way out");
        const pose = poseOf(tile);
        const about = rotation => [rotation.axis, rotation.origin.x, rotation.origin.y, rotation.distanceToPlane];
        const before = about(rotationOf(tile));
        compare(before[0], Qt.vector3d(0, 1, 0));
        turner.go(null, second, { rise: true, tempo: 0.5 });
        turner.paused = true;
        turner.elapsed = 0;
        verifyPose(tile, pose, "without a jump");
        compare(about(rotationOf(tile)), before);
        turner.elapsed = 0.5 * turnOf(turner.arrivingTurns, tile).duration;
        const halfway = poseOf(tile);
        verify(Math.abs(halfway.angle) < Math.abs(pose.angle), "it swings back");
        compare(halfway.lift, 0, "with no jump down to rise from");
        turner.finish();
        verifyPose(tile, { angle: 0, lift: 0, fade: 1 }, "at rest");
    }

    function test_a_navigation_to_a_third_place_does_not_turn_round() {
        turnToSecond();
        turner.elapsed = 0.7 * turner.handOverAt;
        turner.go(second, third);
        turner.paused = true;
        turner.elapsed = 0;
        verify(turner.leavingTurns.length > 0, "the place it went to leaves, whole");
        for (const turn of turner.leavingTurns)
            verifyPose(turn.part.item, { angle: 0, lift: 0, fade: 1 }, "from rest");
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
        turner.elapsed = end - 1000 / 60;
        const lastFrame = grabImage(scene);
        turner.elapsed = end;
        verify(!turner.running, "every part let go as it landed");
        const landed = grabImage(scene);
        wait(100);
        const later = grabImage(scene);
        verify(!lastFrame.equals(landed), "the frame before still moves");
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
        compare(rotationOf(named("summary")), null);
        compare(named("summary").opacity, 1);
    }

    readonly property real frame: 1000 / 240

    // The second place rising at the Start's pace, its clock stopped at its hand-over.
    function riseSecond(options: var) {
        turner.go(null, second, Object.assign({
            rise: true,
            tempo: 0.5
        }, options));
        turner.paused = true;
    }

    function risingNames(): var {
        return turner.arrivingTurns.map(turn => turn.part.item.objectName || "summary");
    }

    function startsAfterHandOver(): var {
        return turner.arrivingTurns.map(turn => turn.at - turner.handOverAt);
    }

    function test_a_rising_part_waits_32_px_down_and_clear_then_shows_only_a_lift_and_a_fade_never_a_turn() {
        riseSecond({
            title: named("heading")
        });
        const tile = named("summary");
        const turn = turnOf(turner.arrivingTurns, tile);
        compare(translateOf(tile).y, Tokens.arriveDistance);
        compare(tile.opacity, 0);
        turner.elapsed = turn.at + turn.duration / 2;
        const lift = translateOf(tile).y;
        verify(lift > 0 && lift < Tokens.arriveDistance, `${lift}`);
        for (const other of turner.arrivingTurns)
            compare(rotationOf(other.part.item), null, other.part.item.objectName);
    }

    function test_every_part_rises_on_ease_landing_over_300_ms_and_fades_in_over_125_with_no_overshoot_frame_by_frame() {
        riseSecond({
            title: named("heading")
        });
        const turns = turner.arrivingTurns;
        const end = Math.max(...turns.map(turn => turn.at + turn.duration));
        const liftAt = (turn, time) => Tokens.arriveDistance * (1 - landing(Math.min(1, Math.max(0, (time - turn.at) / turn.duration))));
        const fadeAt = (turn, time) => landing(Math.min(1, Math.max(0, (time - turn.at) / (125))));
        const before = new Map(turns.map(turn => [turn, {
                lift: Tokens.arriveDistance,
                fade: 0
            }]));
        for (let time = 0; time <= end; time += frame) {
            turner.elapsed = time;
            for (const turn of turns) {
                const item = turn.part.item;
                const lift = translateOf(item)?.y ?? 0;
                const fade = item.opacity;
                const name = `${item.objectName} at ${time} ms`;
                verify(lift >= 0 && lift <= before.get(turn).lift, `${name}: ${lift} after ${before.get(turn).lift}`);
                verify(fade <= 1 && fade >= before.get(turn).fade, `${name}: ${fade} after ${before.get(turn).fade}`);
                verify(lift <= liftAt(turn, time - frame) + 1e-6 && lift >= liftAt(turn, time + frame) - 1e-6, `${name}: lift ${lift}`);
                verify(fade >= fadeAt(turn, time - frame) - 1e-6 && fade <= fadeAt(turn, time + frame) + 1e-6, `${name}: fade ${fade}`);
                before.set(turn, {
                    lift: lift,
                    fade: fade
                });
            }
        }
        turner.elapsed = end;
        compare(turner.turning.length, 0, "each part let go as it landed");
        for (const turn of turns) {
            compare(translateOf(turn.part.item), null, turn.part.item.objectName);
            compare(turn.part.item.opacity, 1, turn.part.item.objectName);
            compare(turn.part.item.layer.enabled, false, turn.part.item.objectName);
        }
    }

    function test_a_part_fades_in_before_it_has_finished_rising() {
        riseSecond({
            title: named("heading")
        });
        const turn = turnOf(turner.arrivingTurns, named("summary"));
        compare(turn.duration, 300);
        compare(turn.fade, 125);
        turner.elapsed = turn.at + 125;
        compare(named("summary").opacity, 1);
        verify(translateOf(named("summary")).y > 0, "still rising");
    }

    function test_the_title_rises_at_once_and_the_others_in_reading_order_from_75_percent_of_its_rise_a_greet_step_apart_four_steps_at_most() {
        riseSecond({
            title: named("heading")
        });
        compare(risingNames(), ["heading", "result", "rerun", "logsButton", "summary"]);
        compare(startsAfterHandOver(), [0, 262.5, 300, 337.5, 337.5]);
    }

    function test_nothing_but_the_title_moves_until_it_is_75_percent_through_and_then_the_first_other_part_follows() {
        riseSecond({
            title: named("heading")
        });
        const others = turner.arrivingTurns.slice(1);
        for (let time = 0; time < 262.5; time += frame) {
            turner.elapsed = time;
            for (const turn of others) {
                compare(translateOf(turn.part.item).y, Tokens.arriveDistance, `${turn.part.item.objectName} at ${time} ms`);
                compare(turn.part.item.opacity, 0);
            }
            if (time > 0)
                verify(translateOf(named("heading")).y < Tokens.arriveDistance, `the title at ${time} ms`);
        }
        turner.elapsed = 262.5 + frame;
        verify(translateOf(named("result")).y < Tokens.arriveDistance, "the first other part has begun");
        compare(translateOf(named("rerun")).y, Tokens.arriveDistance, "the next waits for its own step");
    }

    function test_without_a_title_part_the_first_part_rises_at_once_and_the_others_a_step_apart() {
        riseSecond();
        compare(startsAfterHandOver(), [0, 37.5, 75, 112.5, 112.5]);
        riseSecond({
            title: named("away")
        });
        compare(startsAfterHandOver(), [0, 37.5, 75, 112.5, 112.5], "a title that is none of its parts gives no lead");
    }

    function test_the_rise_is_the_same_32_px_at_full_pace_and_its_times_are_double() {
        riseSecond({
            title: named("heading"),
            tempo: 1
        });
        compare(startsAfterHandOver(), [0, 525, 600, 675, 675]);
        const turn = turnOf(turner.arrivingTurns, named("summary"));
        compare(turn.duration, 600);
        compare(turn.fade, 250);
        compare(translateOf(named("summary")).y, Tokens.arriveDistance);
    }

    function test_in_a_mirrored_place_the_row_rises_from_its_right_where_the_front_is() {
        second.LayoutMirroring.enabled = true;
        second.LayoutMirroring.childrenInherit = true;
        riseSecond({
            title: named("heading")
        });
        const rerun = named("rerun").mapToItem(scene, 0, 0).x;
        const logs = named("logsButton").mapToItem(scene, 0, 0).x;
        verify(rerun > logs, "the first button stands at the right");
        verify(risingNames().indexOf("rerun") < risingNames().indexOf("logsButton"));
    }

    function test_a_place_that_rose_gives_its_tiles_no_second_build_in() {
        riseSecond({
            title: named("heading")
        });
        compare(named("summary").arrival, "turned");
        turner.finish();
        compare(named("summary").arrival, "turned");
        compare(translateOf(named("summary")), null);
    }

    function test_a_rise_held_for_a_finger_stands_on_the_plan_at_any_moment_and_returns_to_its_first_pose() {
        turner.go(null, second, {
            rise: true,
            tempo: 0.5,
            title: named("heading")
        });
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
        turner.go(null, second, {
            rise: true,
            tempo: 0.5,
            title: named("heading")
        });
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
        const angle = rotationOf(first.part.item).angle;
        verify(angle > 0 && angle < Tokens.turnstileInAngle, `${angle}`);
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
        compare(rotationOf(tile).angle, 0);
        turner.drop();
        verify(!turner.running);
        verify(first.visible);
        compare(rotationOf(tile), null, "let go");
        compare(tile.opacity, 1);
    }

    function test_a_paused_turn_shows_whatever_moment_its_elapsed_time_names_earlier_ones_too() {
        turnToSecond();
        const tile = named("tile0");
        const turn = turnOf(turner.leavingTurns, tile);
        turner.elapsed = turn.at + turn.duration * 0.6;
        const later = rotationOf(tile).angle;
        turner.elapsed = turn.at + turn.duration * 0.3;
        verify(rotationOf(tile).angle > later, "back to a smaller swing");
        turner.elapsed = 0;
        compare(rotationOf(tile).angle, 0);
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
