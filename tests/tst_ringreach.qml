pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Notices
import Panel
import Rekta
import Start
import State
import "RingCut.js" as RingCut

// A focus ring flush with a section's leading edge, or brought in at its ends, stays whole: a section keeps the ring's
// reach free where its scroller clips, and the wheel in that reach belongs to the section.
TestCase {
    id: testCase

    name: "RingReach"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1920
    height: 1080

    readonly property string pinkIcon: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAIAAAAC64paAAAAGklEQVR4nGN4aTWLbMQwqnlU86jmUc0DqxkAreu3b+7dCC4AAAAASUVORK5CYII="
    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var start
    property var today
    property NoticeBoard board
    property PlayerChoice choice

    // An MPRIS player as Quickshell has it, as far as "heute" reads it.
    component FakePlayer: QtObject {
        property string identity: "Elisa"
        property string desktopEntry: "org.kde.elisa"
        property int playbackState: PlayerChoice.Playing
        readonly property bool isPlaying: playbackState === PlayerChoice.Playing
        property string trackTitle: "Teardrop"
        property string trackArtist: "Massive Attack"
        property string trackArtUrl: ""
        property bool canRaise: true

        function raise() {}
    }

    Component {
        id: playerComponent

        FakePlayer {}
    }

    Component {
        id: sceneComponent

        Item {
            id: scene

            property alias board: noticeBoard
            property alias choice: players

            Toaster {
                id: region

                width: parent.width
            }

            NoticeBoard {
                id: noticeBoard

                toaster: region
                quiet: true
            }

            PlayerChoice {
                id: players
            }

            StartPlace {
                objectName: "start"
                width: scene.width
                height: scene.height
                // "heute" is the last section here; "zuletzt" has tests of its own (tst_startzuletzt).
                showRecent: false
                pinned: [testCase.fakeApp("systemsettings", 1), testCase.fakeApp("dolphin", 2), testCase.fakeApp("konsole", 1)]
                board: noticeBoard
                playerChoice: players
            }
        }
    }

    function fakeApp(name: string, columns: int): var {
        return {
            id: name,
            name: name,
            icon: testCase.pinkIcon,
            columns: columns,
            rows: 1,
            launch: () => {}
        };
    }

    function fakeWindow(appId: string): var {
        return {
            uuid: appId,
            appId: appId,
            title: appId,
            icon: testCase.pinkIcon,
            lastActivated: 1,
            stackingOrder: 0,
            active: false,
            minimized: false,
            activate: () => {}
        };
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "system";
        makeScene(testCase, testCase.width, testCase.height);
    }

    function cleanup() {
        // A pointer left over from a test would hover what appears under it next.
        mouseMove(testCase, 1, 1);
        Prefs.motion = "system";
        Prefs.theme = "system";
    }

    function makeScene(parent: Item, width: real, height: real): Item {
        const scene = createTemporaryObject(sceneComponent, parent, {
            width: width,
            height: height
        });
        start = findChild(scene, "start");
        today = findChild(start, "heute");
        board = scene.board;
        choice = scene.choice;
        return scene;
    }

    function named(name: string): var {
        return findChild(start, name);
    }

    // Opens the Start without motion, as a reduced-motion user sees it at once, once the rows that came have settled.
    function openNow() {
        wait(Tokens.durationModerate);
        Prefs.motion = "off";
        start.open();
        Prefs.motion = "system";
        waitForRendering(start);
    }

    function play(properties: var): var {
        const player = createTemporaryObject(playerComponent, testCase, properties ?? {});
        choice.players = [player];
        return player;
    }

    // A signal as a notification has them, to connect() to.
    function signal() {
        const handlers = [];
        return {
            connect: handler => handlers.push(handler),
            emit: (...args) => handlers.forEach(handler => handler(...args))
        };
    }

    // A notification as the server hands it over.
    function notify(properties) {
        const fake = Object.assign({
            lastGeneration: false,
            appName: "chat",
            appIcon: "",
            summary: "anna",
            body: "",
            urgency: NoticeBoard.Normal,
            expireTimeout: -1,
            transient: false,
            desktopEntry: "org.example.chat",
            image: testCase.pinkIcon,
            hints: {},
            closed: signal(),
            summaryChanged: signal(),
            bodyChanged: signal()
        }, properties);
        fake.close = reason => fake.closed.emit(reason);
        fake.expire = () => fake.close(NoticeBoard.Expired);
        fake.dismiss = () => fake.close(NoticeBoard.Dismissed);
        fake.actions = [];
        board.arrive(fake);
        return fake;
    }

    // Three notifications, the newest first: cleo, ben, anna.
    function three() {
        notify({ summary: "anna", body: "lunch at noon?" });
        notify({ summary: "ben" });
        notify({ summary: "cleo" });
    }

    // The rows in "heute", from the top, leaving ones too.
    function rows(): var {
        return findChild(today, "todayRows").children.filter(child => child instanceof MessageRow);
    }

    function music(): var {
        return findChild(today, "music");
    }

    // Tall enough for sideways sections.
    readonly property size shortWindow: Qt.size(1000, 500)

    // "heute" with the music and three notifications, and a block below them so that it scrolls even in a tall window.
    function openAt(size: size, spacerFirst: bool) {
        cleanup();
        makeScene(testCase, size.width, size.height);
        play({});
        three();
        const blocks = findChild(named("today"), "blocks");
        createTemporaryObject(spacerComponent, blocks);
        if (spacerFirst) {
            findChild(start, "heute").parent = null;
            findChild(start, "heute").parent = blocks;
        }
        openNow();
    }

    Component {
        id: spacerComponent

        Item {
            width: 10
            height: 400
        }
    }

    function ringCut(item: var): string {
        verify(RingCut.rings(item).length > 0, `a ring shows on ${item}`);
        return RingCut.side(RingCut.cut(item));
    }

    function test_a_heading_flush_with_the_leading_edge_keeps_its_whole_ring_data() {
        return [
            { tag: "1600 × 900", size: Qt.size(1600, 900) },
            { tag: "1000 × 500", size: testCase.shortWindow },
            { tag: "700 × 900, stacked", size: Qt.size(700, 900) }
        ];
    }

    function test_a_heading_flush_with_the_leading_edge_keeps_its_whole_ring(data) {
        openAt(data.size, false);
        for (const section of named("panorama").sectionItems()) {
            section.focusHeading();
            compare(ringCut(findChild(section, "heading")), "", `the ring of ${section.title}`);
        }
    }

    function test_a_control_flush_with_the_leading_edge_keeps_its_whole_ring() {
        openAt(Qt.size(1600, 900), false);
        music().forceActiveFocus(Qt.TabFocusReason);
        verify(music().activeFocus);
        compare(ringCut(music()), "");
    }

    function test_a_section_leaves_the_rings_reach_free_before_its_leading_edge_and_stands_where_it_did() {
        openAt(Qt.size(1600, 900), false);
        const section = named("today");
        compare(section.scroller.mapToItem(section, 0, 0).x, -Geometry.focusRingReach);
        compare(section.scroller.width, section.width + Geometry.focusRingReach);
        compare(section.contentItem.x, Geometry.focusRingReach, "its content stays on the section's edge");
        compare(Geometry.focusRingReach, Geometry.focusRingWidth + 4);
    }

    // A control scrolled to the top or the bottom of a section keeps its whole ring there.
    function test_a_focus_brought_in_from_below_stands_with_its_whole_ring_at_the_top() {
        openAt(testCase.shortWindow, false);
        const section = named("today");
        section.contentY = section.contentHeight - section.height;
        verify(section.contentY > 0, "the section scrolls");
        start.reveal(music());
        music().forceActiveFocus(Qt.TabFocusReason);
        compare(ringCut(music()), "");
        verify(music().mapToItem(section.scroller, 0, 0).y >= Geometry.focusRingReach - 0.01, "at least the ring's reach below the top edge");
    }

    function test_a_focus_brought_in_from_above_stands_with_its_whole_ring_at_the_bottom() {
        openAt(testCase.shortWindow, true);
        const section = named("today");
        const last = rows()[rows().length - 1];
        section.contentY = 0;
        start.reveal(last);
        last.forceActiveFocus(Qt.TabFocusReason);
        verify(section.contentY > 0, "the section scrolled");
        compare(ringCut(last), "");
        const gap = section.scroller.height - (last.mapToItem(section.scroller, 0, 0).y + last.height);
        verify(gap >= Geometry.focusRingReach - 0.01, `${gap} px below it, at least the ring's reach`);
    }

    function test_stacked_a_focus_brought_in_from_below_stands_with_its_whole_ring_at_the_bottom_of_the_panorama() {
        openAt(Qt.size(700, 600), false);
        const panorama = named("panorama");
        verify(!panorama.sideways);
        const last = rows()[rows().length - 1];
        panorama.scroller.contentY = 0;
        start.reveal(last);
        last.forceActiveFocus(Qt.TabFocusReason);
        verify(panorama.scroller.contentY > 0, "the panorama scrolled");
        compare(ringCut(last), "");
    }

    function test_jumps_and_the_strip_land_the_section_flush_at_the_inset_as_before() {
        cleanup();
        makeScene(testCase, 1000, 700);
        start.windows = [fakeWindow("konsole")];
        openNow();
        const panorama = named("panorama");
        const pinned = named("pinned");
        verify(pinned.x - Tokens.spaceXl <= panorama.mostScroll(), "the jump is not held back by the end");
        named("sectionStrip").select(1);
        tryCompare(panorama.scroller, "contentX", pinned.x - Tokens.spaceXl);
        compare(pinned.mapToItem(panorama, 0, 0).x, Tokens.spaceXl, "the section's edge, not the ring's reach before it, stands at the inset");
        compare(named("sectionStrip").currentIndex, 1);
        compare(panorama.gap, Tokens.spaceXl);
        compare(pinned.width, 4 * (Tokens.tileUnit + Tokens.spaceS));
    }

    // The ring's reach before a section is the section's own (its scroller starts there), the rest of the gap the
    // panorama's: a vertical wheel anywhere from the reach's first pixel to the section's last scrolls the section by the
    // panorama's step, as inside it, whether or not the panorama could still pan; just before the reach the panorama pans
    // as in any gap (rekta.js wheel(), :1039–1042).
    function test_a_wheel_in_the_reach_before_a_section_scrolls_it_by_the_step_inside_it_data() {
        const reach = Geometry.focusRingReach;
        return [
            { tag: "the panorama can pan", atEnd: false, dx: -reach / 2, scrolls: true },
            { tag: "the panorama at its end", atEnd: true, dx: -reach / 2, scrolls: true },
            { tag: "the reach's first pixel, can pan", atEnd: false, dx: -reach, scrolls: true },
            { tag: "the reach's first pixel, at its end", atEnd: true, dx: -reach, scrolls: true },
            { tag: "just before the reach, can pan", atEnd: false, dx: -reach - 1, scrolls: false },
            { tag: "just before the reach, at its end", atEnd: true, dx: -reach - 1, scrolls: false },
            { tag: "reference: inside, can pan", atEnd: false, dx: Tokens.spaceL, scrolls: true },
            { tag: "reference: inside, at its end", atEnd: true, dx: Tokens.spaceL, scrolls: true },
            { tag: "its last pixel, can pan", atEnd: false, fromEnd: 1, scrolls: true },
            { tag: "its last pixel, at its end", atEnd: true, fromEnd: 1, scrolls: true }
        ];
    }

    function test_a_wheel_in_the_reach_before_a_section_scrolls_it_by_the_step_inside_it(data) {
        openAt(Qt.size(900, 500), false);
        const panorama = named("panorama");
        const section = named("today");
        const step = Application.styleHints.wheelScrollLines * Geometry.wheelLinePixels;
        // Short of its end by less than a step for the last pixel, which is out of sight at the start.
        const room = data.fromEnd ? step / 2 : panorama.mostScroll();
        panorama.scroller.contentX = panorama.mostScroll() - (data.atEnd ? 0 : room);
        const along = panorama.scroller.contentX;
        const at = section.mapToItem(testCase, data.fromEnd ? section.width - data.fromEnd : data.dx, section.height / 2);
        verify(at.x >= 0 && at.x < start.width, `${at.x} is in sight`);
        mouseWheel(testCase, at.x, at.y, 0, -120);
        compare(section.contentY, data.scrolls ? step : 0, "the section");
        compare(panorama.scroller.contentX, data.scrolls || data.atEnd ? along : Math.min(along + step, panorama.mostScroll()), "the panorama");
    }
}
