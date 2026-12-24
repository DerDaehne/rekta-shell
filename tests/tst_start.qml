pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import Start
import "ContactSheets.js" as ContactSheets
import "ManyApps.js" as ManyApps

TestCase {
    id: testCase

    name: "Start"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1600
    height: 900

    // What the fake windows and apps were asked to do, oldest first.
    property var calls: []
    // The keys the Start left unused, which come on to its parent.
    property var passed: []
    // The destroyable docs window has gone.
    property bool docsGone: false

    Keys.onPressed: event => testCase.passed = [...testCase.passed, event.key]

    // Coloured 20 × 20 squares as PNG (the check has no SVG image plugin), as an app's own icon is coloured.
    readonly property string blueIcon: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAIAAAAC64paAAAAGklEQVR4nGOQnfmZbMQwqnlU86jmUc0DqxkAaSeYL8S+KvQAAAAASUVORK5CYII="
    readonly property string pinkIcon: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAIAAAAC64paAAAAGklEQVR4nGN4aTWLbMQwqnlU86jmUc0DqxkAreu3b+7dCC4AAAAASUVORK5CYII="
    // 128 × 128, larger than a launch tile's largest icon, as an icon theme offers it.
    readonly property string largeIcon: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAACWElEQVR42u3dUU7DQAwEUJ+ME3JQbgG/VCBoaRJsz6vk/92Z1wjRZFNvL6910LybS+eQ3pQejkHx4RAUHw5B8eEQlB+OQPnhCJQfjkD54QiUH44AAACUn4wAAACUn4wAAACUn4wAAAAASAcgiOABAAAhAGAAMACsnkc/AASVnYyilJ6NoRSfDaGUno2hlJ+NoBSfDaEUnw2hlJ+NoJSfjaCUn42glJ+NoJSfjaBSyp++ntUAJgS8FUFtK996BwGYHOQWBDW9/C1XMAAG/yEFQHD50/c0EsDWf19HANj+69q0/ZVwsvc5BkDSnUsALLnxEoDg8qfsGwAAhJC8fwAA6BmA5xWXAEj/9nfPoXz7s68CAAAAAAAAAKD8TAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgR+DAAAAAAAAAMBNoW4KdRVwW7irgAdDAAAAAg+HAgAABA6IcESMI2IcEuWQKAgcEwfBxH05KjZ8Tw6LDt+L4+LD9+GFEYFrbwPg6CCvCHPaetsDOCPUM4KdsMaxAM4K+Jmwu61nPYArQu/y6ZS5V8cGl98SwGYEHbP2+vjg8lsD2ISgc8atAWxA0D3f9gCmQpiS6xgAUyBMy3McgM4IJmY5EkAnDNPzGw/gvyBsyW0NgCswbMxqJYAjUKTkEgPAAGAAMAAYAMwtAAhypwAAAAAAIIgsHwAAbgBAEFY+AAB8AQBBUPkAAPAtAAhCyv8JAAQB5f8GAILl5d8DAILF5d8LAIKl5T8CAIRlxf8VAAhLin8WAAjDiz8KAAwDS/88H4wqiKkZ03rgAAAAAElFTkSuQmCC"

    // On the first desktop and screen, where the side panel shows.
    function fakeWindow(title: string, lastActivated: real): var {
        const window = {
            uuid: title,
            title: title,
            icon: testCase.blueIcon,
            lastActivated: lastActivated,
            stackingOrder: 0,
            active: false,
            desktops: ["desktop-1"],
            onAllDesktops: false,
            screen: "screen-1",
            activate: () => testCase.calls = [...testCase.calls, `activate ${title}`]
        };
        window.isOn = screen => window.screen === screen;
        return window;
    }

    // Konsole and the docs, the docs with the keyboard.
    function windowsWithTheDocsActive(): var {
        const docs = fakeWindow("Rekta Design — docs", 30);
        docs.active = true;
        return [fakeWindow("konsole: build", 10), docs];
    }

    function fakeApp(name: string, columns: int): var {
        return {
            id: `org.example.${name}`,
            name: name,
            icon: testCase.pinkIcon,
            columns: columns,
            rows: 1,
            launch: () => testCase.calls = [...testCase.calls, `launch ${name}`]
        };
    }

    Component {
        id: startComponent

        StartPlace {
            // The panorama these tests measure ends with "heute"; "zuletzt" has tests of its own (tst_startzuletzt).
            showRecent: false
            width: testCase.width
            height: testCase.height
            windows: [testCase.fakeWindow("konsole: build", 10), testCase.fakeWindow("Rekta Design — docs", 30)]
            desktop: "desktop-1"
            panelScreen: "screen-1"
            pinned: [testCase.fakeApp("systemsettings", 1), testCase.fakeApp("dolphin", 2), testCase.fakeApp("konsole", 1)]
        }
    }

    // Stands where a window's preview goes; it knows the window it shows and reports the size of the window's picture
    // once there is one, as kpipewire does. A bar along its top and a ring in its middle show how it is cut.
    Component {
        id: previewComponent

        Rectangle {
            property var window
            readonly property size pictureSize: window?.pictureSize ?? Qt.size(0, 0)

            objectName: `preview of ${window?.title}`
            color: "steelblue"

            Rectangle {
                width: parent.width
                height: parent.height / 8
                color: "midnightblue"
            }

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height) / 2
                height: width
                radius: width / 2
                color: "transparent"
                border.color: "white"
                border.width: 4
            }
        }
    }

    // A surface of the shell's own that takes the keyboard from the Start's; not the test's transient, which would
    // count the test's window active along with it.
    Component {
        id: otherSurface

        Window {
            transientParent: null
            width: 100
            height: 100
            visible: true
        }
    }

    // A window whose title changes on its own, as a terminal's spinner or a player's time changes it.
    Component {
        id: liveWindow

        QtObject {
            property string uuid: "spinner"
            property string title: "⠋ building"
            property string icon: testCase.blueIcon
            property real lastActivated: 40
            property int stackingOrder: 0
            property bool active: false

            function activate() {
            }
        }
    }

    // The docs with the keyboard, as an object that can be destroyed like the shell's own window entries.
    Component {
        id: closingWindow

        QtObject {
            property string uuid: "docs"
            property string title: "Rekta Design — docs"
            property string icon: testCase.blueIcon
            property real lastActivated: 30
            property int stackingOrder: 0
            property bool active: true
            property bool minimized: false

            function activate() {
                testCase.calls = [...testCase.calls, `activate ${title}`];
            }

            Component.onDestruction: testCase.docsGone = true
        }
    }

    // A window beside the Start's that draws only when asked: a frame asked of it after a change comes after any frame
    // that change asked of the Start's, as both wait the same time for their turn.
    Component {
        id: witnessWindow

        Window {
            property int frames: 0

            transientParent: null
            width: 20
            height: 20
            visible: true
            onFrameSwapped: frames++
        }
    }

    // The Start on a surface of its own, mapped while it is closed as the shell's is, so only its own frames count.
    Component {
        id: startSurface

        Window {
            readonly property alias place: place
            property int frames: 0

            transientParent: null
            width: testCase.width
            height: testCase.height
            visible: true
            onFrameSwapped: frames++

            StartPlace {
                id: place

                anchors.fill: parent
                showRecent: false
                pinned: [testCase.fakeApp("dolphin", 2)]
            }
        }
    }

    SignalSpy {
        id: swapSpy

        target: testCase.Window.window
        signalName: "frameSwapped"
    }

    SignalSpy {
        id: closedSpy

        signalName: "closed"
    }

    SignalSpy {
        id: takenSpy

        signalName: "keyboardTaken"
    }

    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var start
    property var turner

    function init() {
        KeyboardHand.leads = true;
        KeyboardHand.keyed = false;
        failOnWarning(/TypeError|ReferenceError|Binding loop|Unable to assign/);
        // Without motion unless a test is about it: the keys and their targets are the same either way.
        Prefs.motion = "off";
        calls = [];
        passed = [];
        docsGone = false;
        start = createTemporaryObject(startComponent, testCase);
        turner = findChild(start, "turn");
        closedSpy.target = start;
        closedSpy.clear();
        takenSpy.target = start;
        takenSpy.clear();
    }

    // The theme, ground and contrast of a contact sheet's colour set.
    function useColours(set: string) {
        Prefs.theme = set === "light" ? "light" : "dark";
        Prefs.ground = set.startsWith("black") ? "black" : "normal";
        Prefs.contrast = set === "black-contrast" ? "more" : "system";
    }

    function cleanup() {
        Prefs.contrast = "system";
        Prefs.ground = "normal";
        Prefs.contrast = "system";
        testCase.width = 1600;
        testCase.height = 900;
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.density = "auto";
        Tokens.moreContrast = false;
    }

    function named(name: string): var {
        return findChild(start, name);
    }

    function tilesIn(section: string): var {
        return findChild(named(section), "grid").children.filter(item => (item as Tile) !== null);
    }

    // Opens the Start without motion, as a reduced-motion user sees it at once.
    function openNow() {
        const motion = Prefs.motion;
        Prefs.motion = "off";
        start.open();
        Prefs.motion = motion;
        waitForRendering(start);
    }

    function test_the_start_place_is_a_panorama_as_wide_as_the_surface_under_the_pivots() {
        start.width = 1200;
        openNow();
        const panorama = named("panorama");
        compare(panorama.mapToItem(start, 0, 0).x, 0);
        compare(panorama.width, start.width);
        compare(named("pivot").x, Tokens.spaceXl);
        compare(named("sectionStrip").x, Tokens.spaceXl);
        compare(named("sectionStrip").y, named("pivot").height);
        compare(panorama.y, named("sectionStrip").y + named("sectionStrip").height);
    }

    function test_the_pivot_leads_then_the_strip_then_running_beside_pinned_in_the_panorama() {
        openNow();
        compare(named("pivot").titles, ["start", "alle apps"]);
        compare(named("pivot").currentIndex, 0);
        compare(named("sectionStrip").titles, ["läuft", "angeheftet", "heute"]);
        compare(named("sectionStrip").level, "facet");
        const running = named("running").mapToItem(start, 0, 0);
        const pinned = named("pinned").mapToItem(start, 0, 0);
        verify(named("panorama").y <= running.y, "below the strip");
        compare(running.y, pinned.y);
        compare(running.x, Tokens.spaceXl);
        compare(pinned.x, running.x + named("running").width + Tokens.spaceXl, "running first, a space-xl apart");
        compare(findChild(named("running"), "heading").text, "läuft");
        compare(findChild(named("pinned"), "heading").text, "angeheftet");
    }

    function test_a_section_has_space_xl_above_and_below_and_space_l_under_its_heading() {
        openNow();
        const section = named("pinned");
        const heading = findChild(section, "heading");
        const grid = findChild(section, "grid");
        compare(heading.mapToItem(section, 0, 0).y, Tokens.spaceXl);
        compare(grid.mapToItem(section, 0, 0).y, heading.mapToItem(section, 0, 0).y + heading.height + Tokens.spaceL);
        compare(section.implicitHeight, grid.mapToItem(section, 0, 0).y + grid.height + Tokens.spaceXl);
    }

    function test_the_pivot_is_light_and_larger_than_the_section_headings_which_are_larger_than_the_tile_names() {
        openNow();
        const pivot = named("pivot");
        const active = findChild(pivot, "word");
        const names = tilesIn("pinned").map(tile => findChild(tile, "name"));
        const heading = findChild(named("pinned"), "heading");
        compare(active.font.weight, Tokens.fontWeightLight);
        compare(heading.font.pixelSize, Math.floor(Tokens.fluid(Tokens.fontSizeLead, start.width)));
        compare(names[0].font.pixelSize, Tokens.fontSizeXs);
        verify(pivot.inactiveSize > heading.font.pixelSize, "the inactive title above the heading");
        verify(active.font.pixelSize > pivot.inactiveSize, "the active title above the inactive one");
        verify(heading.font.pixelSize > names[0].font.pixelSize, "the heading above the tile names");
        compare(findChild(tilesIn("running")[0], "title").font.pixelSize, Tokens.fontSizeS);
    }

    function test_each_window_gets_a_two_unit_tile_the_most_recent_first_with_its_title() {
        openNow();
        const tiles = tilesIn("running");
        compare(tiles.length, 2);
        compare(tiles[0].title, "Rekta Design — docs");
        compare(tiles[1].title, "konsole: build");
        compare(tiles[0].columns, 2);
        compare(tiles[0].width, 2 * Tokens.tileUnit + Tokens.spaceS);
        compare(findChild(tiles[0], "title").text, "Rekta Design — docs");
        compare(findChild(tiles[0], "title").lineCount, 1);
        compare(findChild(tiles[0], "title").color, Tokens.color.textPrimary);
        compare(findChild(tiles[0], "icon").width, Geometry.iconSize);
    }

    // The frames `surface` draws once `change` has run, counted until `witness` has drawn after it.
    function framesAfter(surface: var, witness: var, change: var): int {
        const before = surface.frames;
        const asked = witness.frames;
        change();
        witness.update();
        tryVerify(() => witness.frames > asked, 5000, "the witness draws when asked");
        return surface.frames - before;
    }

    function waitForRest(surface: var, witness: var) {
        let resting = false;
        for (let tries = 0; tries < 20 && !resting; tries++)
            resting = framesAfter(surface, witness, () => {}) === 0;
        verify(resting, "the Start's surface comes to rest");
    }

    function test_a_title_that_changes_while_the_start_is_closed_draws_no_frame_and_shows_once_it_opens() {
        const surface = createTemporaryObject(startSurface, testCase);
        const witness = createTemporaryObject(witnessWindow, testCase);
        const spinner = createTemporaryObject(liveWindow, testCase);
        const place = surface.place;
        const shownTitle = () => findChild(findChild(findChild(place, "running"), "grid").children.find(item => (item as Tile) !== null), "title").text;
        // Each new window takes the activation once the event loop turns, the witness last, and the Start's surface draws
        // as it gains and loses it: that settles before any frame is counted.
        tryVerify(() => witness.active && !surface.active, 5000, "the witness, mapped last, ends up active");
        place.windows = [spinner];
        place.open();
        tryCompare(place, "phase", "open");
        compare(shownTitle(), "⠋ building");
        place.close(null);
        tryCompare(place, "shown", false);
        waitForRest(surface, witness);
        compare(framesAfter(surface, witness, () => spinner.title = "⠙ building"), 0, "no frame for a title the closed Start does not show");
        place.open();
        tryCompare(place, "phase", "open");
        compare(shownTitle(), "⠙ building");
        waitForRest(surface, witness);
        compare(framesAfter(surface, witness, () => spinner.title = "⠹ building"), 1, "the open Start draws the new title");
        compare(shownTitle(), "⠹ building");
    }

    function test_a_title_that_changed_while_the_start_was_closed_shows_from_the_first_frame_of_an_opening() {
        const surface = createTemporaryObject(startSurface, testCase);
        const spinner = createTemporaryObject(liveWindow, testCase);
        const later = createTemporaryObject(liveWindow, testCase, {
            uuid: "later",
            title: "⠋ testing"
        });
        const place = surface.place;
        const shownTitles = () => findChild(findChild(place, "running"), "grid").children.filter(item => (item as Tile) !== null).map(tile => findChild(tile, "title").text).sort();
        Prefs.motion = "system";
        place.windows = [spinner];
        spinner.title = "⠙ building";
        place.windows = [spinner, later];
        place.open();
        compare(place.phase, "opening");
        compare(shownTitles(), ["⠋ testing", "⠙ building"], "an opening shows the titles as they are now");
        place.close(null);
        tryCompare(place, "shown", false);
        spinner.title = "⠹ building";
        place.followSwipe(0.3);
        compare(place.phase, "following");
        compare(shownTitles(), ["⠋ testing", "⠹ building"], "a finger's opening shows the titles as they are now");
    }

    function test_without_windows_the_running_section_is_gone() {
        openNow();
        start.windows = [];
        verify(!named("running").visible);
        compare(named("sectionStrip").titles, ["angeheftet", "heute"], "its title leaves the strip too");
        tryCompare(named("pinned"), "x", Tokens.spaceXl);
    }

    function test_without_a_preview_the_upper_part_shows_the_tile_surface() {
        openNow();
        const tile = tilesIn("running")[0];
        verify(findChild(tile, "preview").item === null);
        compare(findChild(tile, "fill").color, Tokens.color.surface);
    }

    function test_a_preview_fills_the_whole_width_down_to_the_foot_without_padding() {
        start.preview = previewComponent;
        openNow();
        const tile = tilesIn("running")[0];
        const upper = findChild(tile, "upper");
        const foot = findChild(tile, "foot");
        compare(Qt.rect(upper.x, upper.y, upper.width, upper.height), Qt.rect(0, 0, tile.width, foot.y));
        compare(foot.y + foot.height, tile.height, "the foot ends with the tile");
        const preview = findChild(tile, "preview");
        compare(preview.item.window.title, "Rekta Design — docs");
        compare(Qt.rect(preview.x, preview.y, preview.width, preview.height), Qt.rect(0, 0, upper.width, upper.height), "before its first picture it covers the upper part");
        compare(preview.item.width, preview.width);
    }

    // A preview streams its window while it has it, so the stream ends with the Start.
    function test_a_preview_has_its_window_from_the_opening_until_the_start_has_gone() {
        Prefs.motion = "on";
        start.preview = previewComponent;
        const window = () => findChild(tilesIn("running")[0], "preview").item.window;
        compare(window(), null, "not while the Start is closed");
        start.open();
        compare(start.phase, "opening");
        compare(window()?.title, "Rekta Design — docs", "from the opening, so the first frame comes as the tiles turn in");
        tryVerify(() => start.phase === "open", 3000);
        keyClick(Qt.Key_Escape);
        compare(start.phase, "closing");
        compare(window()?.title, "Rekta Design — docs", "while the tiles turn out");
        tryVerify(() => !start.shown, 3000);
        compare(window(), null, "not once the Start has gone");
    }

    function test_pressing_a_window_tile_brings_the_window_forward_and_closes_the_start() {
        openNow();
        mouseClick(tilesIn("running")[1]);
        compare(calls, ["activate konsole: build"]);
        verify(!start.wanted);
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_pressing_a_pinned_tile_launches_its_app_and_closes_the_start() {
        openNow();
        mouseClick(tilesIn("pinned")[1]);
        compare(calls, ["launch dolphin"]);
        verify(!start.wanted);
    }

    function test_closing_without_a_press_gives_the_keyboard_back_to_the_window_that_had_it_at_once() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openNow();
        keyClick(Qt.Key_Escape);
        compare(calls, ["activate Rekta Design — docs"]);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls.length, 1);
    }

    function test_over_a_full_screen_window_the_keyboard_goes_back_only_once_the_surface_has_risen_above_it() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        start.overFullScreen = true;
        openNow();
        let framesBefore = -1;
        start.windows.forEach(window => window.activate = () => {
            framesBefore = swapSpy.count;
            calls = [...calls, `activate ${window.title}`];
        });
        keyClick(Qt.Key_Escape);
        swapSpy.clear();
        compare(calls, [], "not before a frame has told KWin the new layer");
        tryVerify(() => calls.length === 1, 1000);
        verify(framesBefore >= 1, `a frame was shown before: ${framesBefore}`);
        verify(turner.running, "while the parts still go");
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["activate Rekta Design — docs"]);
    }

    function test_over_a_full_screen_window_called_back_at_once_the_start_keeps_the_keyboard() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        start.overFullScreen = true;
        openNow();
        keyClick(Qt.Key_Escape);
        start.toggle();
        tryVerify(() => start.phase === "open", 3000);
        compare(calls, []);
    }

    function test_a_window_that_minimises_itself_while_the_start_is_open_stays_minimised_and_the_most_recent_shown_window_gets_the_keyboard() {
        start.windows = [...windowsWithTheDocsActive(), fakeWindow("player", 20)];
        openNow();
        start.windows.find(window => window.title === "Rekta Design — docs").minimized = true;
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["activate player"]);
    }

    function test_a_window_that_closes_while_the_start_is_open_leaves_the_keyboard_to_the_most_recent_window_that_shows() {
        start.windows = windowsWithTheDocsActive();
        openNow();
        start.windows = start.windows.filter(window => window.title !== "Rekta Design — docs");
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["activate konsole: build"]);
    }

    // The shell's window model destroys a window's object as the window closes, which turns references to it into null.
    function test_a_window_whose_object_goes_as_it_closes_while_the_start_is_open_leaves_the_keyboard_to_the_most_recent_window_that_shows() {
        const docs = closingWindow.createObject(testCase);
        start.windows = [fakeWindow("konsole: build", 10), docs];
        openNow();
        start.windows = start.windows.filter(window => window !== docs);
        docs.destroy();
        tryVerify(() => docsGone, 1000);
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["activate konsole: build"]);
    }

    function test_when_no_window_shows_any_more_closing_activates_none() {
        start.windows = windowsWithTheDocsActive();
        openNow();
        tryVerify(() => start.Window.active, 2000);
        start.windows.forEach(window => window.minimized = true);
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, []);
        verify(start.Window.active);
        verify(!start.leavesWithKeyboard, "nothing was handed back, so the bar's popups wait no longer");
    }

    function test_without_a_window_that_had_the_keyboard_closing_activates_none() {
        openNow();
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, []);
    }

    // The side panel goes as the Start opens; KWin would hand the keyboard on to the most recent window as it went.
    function test_opened_while_the_side_panel_had_the_keyboard_closing_gives_it_to_the_most_recent_window_that_shows() {
        start.windows = [fakeWindow("konsole: build", 10), fakeWindow("Rekta Design — docs", 30), fakeWindow("player", 20)];
        start.windows[1].minimized = true;
        start.panelHasKeyboard = true;
        openNow();
        start.panelHasKeyboard = false;
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["activate player"]);
    }

    // KWin hands the keyboard on only within the current virtual desktop: on an empty one it activates none.
    function test_opened_while_the_side_panel_had_the_keyboard_on_an_empty_desktop_closing_activates_no_window_of_another_desktop() {
        start.desktop = "desktop-2";
        start.panelHasKeyboard = true;
        openNow();
        start.panelHasKeyboard = false;
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, []);
    }

    function test_opened_while_the_side_panel_had_the_keyboard_closing_gives_it_to_the_most_recent_window_on_this_desktop() {
        start.windows = [fakeWindow("konsole: build", 10), fakeWindow("Rekta Design — docs", 30)];
        start.windows[1].desktops = ["desktop-2"];
        start.panelHasKeyboard = true;
        openNow();
        start.panelHasKeyboard = false;
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["activate konsole: build"]);
    }

    function test_opened_while_the_side_panel_had_the_keyboard_closing_gives_it_to_a_window_on_every_desktop() {
        start.windows = [fakeWindow("konsole: build", 10), fakeWindow("Rekta Design — docs", 30)];
        start.windows[1].desktops = [];
        start.windows[1].onAllDesktops = true;
        start.panelHasKeyboard = true;
        openNow();
        start.panelHasKeyboard = false;
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["activate Rekta Design — docs"]);
    }

    // KWin's default separate screen focus: the next window stands on the screen of the one that went.
    function test_opened_while_the_side_panel_had_the_keyboard_closing_gives_it_to_the_most_recent_window_on_the_panels_screen() {
        start.windows = [fakeWindow("konsole: build", 10), fakeWindow("Rekta Design — docs", 30)];
        start.windows[1].screen = "screen-2";
        start.panelHasKeyboard = true;
        openNow();
        start.panelHasKeyboard = false;
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["activate konsole: build"]);
    }

    function test_opened_while_the_side_panel_had_the_keyboard_a_choice_activates_no_other_window() {
        start.panelHasKeyboard = true;
        openNow();
        mouseClick(tilesIn("pinned")[1]);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["launch dolphin"]);
    }

    function test_after_a_launch_or_a_window_choice_the_window_that_had_the_keyboard_is_not_activated() {
        start.windows = windowsWithTheDocsActive();
        Prefs.motion = "off";
        start.open();
        waitForRendering(start);
        mouseClick(tilesIn("pinned")[1]);
        start.open();
        waitForRendering(start);
        mouseClick(tilesIn("running")[1]);
        compare(calls, ["launch dolphin", "activate konsole: build"]);
    }

    // A launched app's window comes while the Start turns out, and the running tiles are made anew.
    function test_a_window_that_comes_while_the_start_turns_out_after_a_launch_leaves_no_glass() {
        Prefs.motion = "on";
        openNow();
        mouseClick(tilesIn("pinned")[1]);
        verify(turner.running);
        start.windows = [...start.windows, fakeWindow("dolphin", 40)];
        tryVerify(() => closedSpy.count === 1, 3000);
        verify(!start.shown);
        verify(!findChild(start, "glass").visible);
    }

    // KWin takes the keyboard from the docs as the Start opens, then gives it to a window that came while it stood.
    function test_a_window_that_takes_the_keyboard_from_the_open_start_turns_it_out_forward_and_keeps_the_keyboard() {
        start.windows = windowsWithTheDocsActive();
        start.windowHasKeyboard = true;
        openNow();
        start.windowHasKeyboard = false;
        Prefs.motion = "on";
        start.windows = [...start.windows, fakeWindow("dolphin", 40)];
        start.windowHasKeyboard = true;
        verify(!start.wanted);
        verify(turner.running);
        verify(!turner.back);
        compare(turner.pressedTile, null);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, [], "the docs, which had the keyboard as the Start opened, do not take it back");
    }

    function test_the_window_that_has_the_keyboard_as_the_start_opens_leaves_it_open() {
        start.windows = windowsWithTheDocsActive();
        start.windowHasKeyboard = true;
        openNow();
        compare(start.phase, "open");
    }

    // The side panel has the keyboard as the Start opens and goes at once; KWin hands the keyboard to the last window
    // before the Start takes it. The Start had the keyboard the time before.
    function test_a_window_kwin_activates_before_the_start_had_the_keyboard_leaves_it_open() {
        openNow();
        keyClick(Qt.Key_Escape);
        compare(start.phase, "closed");
        const panel = createTemporaryObject(otherSurface, testCase);
        tryVerify(() => !start.Window.active, 2000);
        compare(takenSpy.count, 0, "the Start had closed, so no popup of the bar waited for it");
        start.windowHasKeyboard = false;
        openNow();
        start.windowHasKeyboard = true;
        compare(start.phase, "open");
        panel.visible = false;
        start.Window.window.requestActivate();
        tryVerify(() => start.Window.active, 2000);
        start.windowHasKeyboard = false;
        start.windowHasKeyboard = true;
        verify(!start.wanted, "a window that takes the keyboard after that one still sends it out");
    }

    // Closed back, the Start hands the keyboard to the window that had it as it opened.
    function test_a_window_that_takes_the_keyboard_while_the_start_is_closed_leaves_it_closed() {
        start.windows = windowsWithTheDocsActive();
        start.windowHasKeyboard = true;
        openNow();
        start.windowHasKeyboard = false;
        keyClick(Qt.Key_Escape);
        compare(start.phase, "closed");
        compare(calls, ["activate Rekta Design — docs"]);
        start.windowHasKeyboard = true;
        compare(start.phase, "closed");
        compare(closedSpy.count, 1);
    }

    // Opaque, with no turn's rotation left on it.
    function atRest(item: Item): bool {
        return item.opacity === 1 && Array.from(item.transform).every(transform => (transform as Rotation) === null);
    }

    function pinnedAtRest(): bool {
        return [findChild(named("pinned"), "heading"), ...tilesIn("pinned")].every(atRest);
    }

    function test_window_tiles_made_anew_while_the_start_turns_out_leave_the_pinned_apps_whole_at_the_next_opening() {
        Prefs.motion = "on";
        openNow();
        mouseClick(tilesIn("pinned")[1]);
        start.windows = [...start.windows, fakeWindow("dolphin", 40)];
        tryVerify(() => !start.shown, 3000);
        start.open();
        tryVerify(() => start.phase === "open", 3000);
        verify(pinnedAtRest());
    }

    // Desktop entries that come late, or a new start.json, make the pinned tiles anew.
    function test_pinned_apps_that_come_while_the_start_turns_in_all_show() {
        Prefs.motion = "on";
        start.open();
        tryVerify(() => turner.running, 2000);
        start.pinned = [fakeApp("kate", 1), ...start.pinned];
        tryVerify(() => start.phase === "open", 3000);
        compare(tilesIn("pinned").length, 4);
        verify(pinnedAtRest());
    }

    function test_a_pinned_tile_shows_its_name_along_the_bottom_and_spans_its_units() {
        openNow();
        const dolphin = tilesIn("pinned")[1];
        compare(dolphin.columns, 2);
        compare(findChild(dolphin, "name").text, "dolphin");
        const icon = findChild(dolphin, "icon");
        compare(Qt.point(icon.x, icon.y), Qt.point(Geometry.tilePadding, Geometry.tilePadding));
        compare(icon.width, Tokens.tileIcon);
        compare(findChild(dolphin, "name").color, Tokens.color.textPrimary);
    }

    // The launch tile (tiles.md:144–159; rekta.css:221–232).

    function test_an_app_tile_has_its_icon_at_tile_icon_in_its_padding_and_its_name_at_the_foot_in_xs_semibold() {
        start.pinned = [Object.assign(fakeApp("dolphin", 1), { icon: largeIcon })];
        openNow();
        const tile = tilesIn("pinned")[0];
        const icon = findChild(tile, "icon");
        compare(Qt.rect(icon.x, icon.y, icon.width, icon.height), Qt.rect(Geometry.tilePadding, Geometry.tilePadding, Tokens.tileIcon, Tokens.tileIcon));
        const name = findChild(tile, "name");
        compare(name.text, "dolphin", "as the app writes it");
        compare(name.font.pixelSize, Tokens.fontSizeXs);
        compare(name.font.weight, Tokens.fontWeightSemibold);
        compare(name.font.letterSpacing, 0, "no kicker's tracking");
        compare(name.lineHeight, Tokens.fontSizeXs * Tokens.lineHeightCompact);
        compare(name.color, Tokens.color.textPrimary);
        compare(name.mapToItem(tile, 0, 0).x, Geometry.tilePadding);
        compare(name.mapToItem(tile, 0, name.height).y, tile.height - Geometry.tilePadding, "at the foot");
        compare(findChild(tile, "fill").color, Tokens.color.surface);
    }

    function test_an_app_tile_two_units_high_has_its_icon_at_tile_icon_large_and_one_unit_high_at_tile_icon() {
        start.pinned = [Object.assign(fakeApp("kate", 2), { rows: 2, icon: largeIcon }), Object.assign(fakeApp("dolphin", 2), { icon: largeIcon })];
        openNow();
        const [kate, dolphin] = tilesIn("pinned").map(tile => findChild(tile, "icon"));
        compare(Qt.size(kate.width, kate.height), Qt.size(Tokens.tileIconLarge, Tokens.tileIconLarge));
        compare(Qt.size(dolphin.width, dolphin.height), Qt.size(Tokens.tileIcon, Tokens.tileIcon), "two units wide, one high");
    }

    function test_an_app_icon_is_asked_of_its_source_at_its_size_and_never_stretched_up() {
        start.pinned = [Object.assign(fakeApp("kate", 2), { rows: 2, icon: largeIcon }), fakeApp("konsole", 1)];
        openNow();
        const [kate, konsole] = tilesIn("pinned").map(tile => findChild(tile, "icon"));
        const large = findChild(kate, "picture");
        const small = findChild(konsole, "picture");
        tryCompare(large, "status", Image.Ready);
        tryCompare(small, "status", Image.Ready);
        compare(large.sourceSize, Qt.size(Tokens.tileIconLarge, Tokens.tileIconLarge));
        compare(Qt.size(large.width, large.height), Qt.size(Tokens.tileIconLarge, Tokens.tileIconLarge), "a larger picture comes down to its size");
        compare(small.sourceSize, Qt.size(Tokens.tileIcon, Tokens.tileIcon));
        compare(Qt.size(small.width, small.height), Qt.size(20, 20), "a 20px picture stays 20px");
        compare(small.mapToItem(konsole, 0, 0), Qt.point((Tokens.tileIcon - 20) / 2, (Tokens.tileIcon - 20) / 2), "in the middle of its place");
    }

    function test_a_long_app_name_stays_on_one_line_cut_at_its_end() {
        start.pinned = [fakeApp("Systemeinstellungen und noch viel mehr", 1)];
        openNow();
        const tile = tilesIn("pinned")[0];
        const name = findChild(tile, "name");
        compare(name.lineCount, 1);
        compare(name.elide, Text.ElideRight);
        verify(name.truncated);
        compare(name.width, tile.width - 2 * Geometry.tilePadding);
    }

    function countOn(tile: var): string {
        const count = findChild(tile, "count");
        return count.visible ? count.text : "";
    }

    function test_a_pinned_tile_carries_its_apps_count_at_its_top_trailing_corner_and_none_at_zero() {
        start.pinned = [fakeApp("Konsole", 1), fakeApp("Kate", 2)];
        start.unseen = { "org.example.Konsole": 4 };
        openNow();
        const [konsole, kate] = tilesIn("pinned");
        compare([countOn(konsole), countOn(kate)], ["4", ""]);
        const count = findChild(konsole, "count");
        compare(count.mapToItem(konsole, count.width, 0), Qt.point(konsole.width - Geometry.tilePadding, Geometry.tilePadding));
        compare(konsole.Accessible.name, "Konsole, 4 ungelesen");
        compare(kate.Accessible.name, "Kate");
    }

    function test_an_app_tile_in_alle_apps_carries_its_apps_count() {
        start.unseen = { "org.example.Konsole": 4 };
        openOnAllApps(["Kate", "Konsole"]);
        compare(start.letterTiles().map(tile => [tile.name, countOn(tile)]), [["Kate", ""], ["Konsole", "4"]]);
    }

    function test_an_app_tile_among_the_hits_carries_its_apps_count_the_best_hit_too() {
        start.unseen = { "org.example.Konsole": 4, "org.example.Kate": 1 };
        openWithApps();
        typeNow("k");
        const counts = start.hitTiles().reduce((all, tile) => Object.assign(all, {
                [tile.name]: countOn(tile)
            }), {});
        compare(counts, { "Kate": "1", "Konsole": "4", "KWrite": "" });
        verify(start.hitTiles()[0].best);
        compare(countOn(start.hitTiles()[0]), counts[start.hitTiles()[0].name]);
    }

    function test_a_new_count_on_a_tile_in_the_start_peeks_and_under_reduced_motion_stands_at_once() {
        Prefs.motion = "on";
        mouseMove(testCase, testCase.width - 1, testCase.height - 1);
        start.pinned = [fakeApp("Konsole", 1)];
        start.unseen = { "org.example.Konsole": 2 };
        openNow();
        const tile = tilesIn("pinned")[0];
        const ghost = findChild(tile, "markedGhost");
        start.unseen = { "org.example.Konsole": 3 };
        compare(countOn(tile), "3");
        verify(ghost.visible, "a number replacing a number peeks");
        compare(ghost.text, "2");
        tryCompare(ghost, "visible", false, 3 * Tokens.durationModerate);
        Prefs.motion = "off";
        start.unseen = { "org.example.Konsole": 5 };
        compare(countOn(tile), "5");
        verify(!ghost.visible, "under reduced motion it stands at once");
    }

    function test_the_best_hit_carries_enter_and_bester_treffer_after_its_name_cut_short() {
        start.apps = [searchableApp("Kontrollzentrum für alle Einstellungen des Systems", "Settings", [])];
        start.unseen = { "org.example.Kontrollzentrum für alle Einstellungen des Systems": 2 };
        openNow();
        typeNow("kontroll");
        const best = start.hitTiles()[0];
        verify(best.best);
        const name = findChild(best, "name");
        const hint = findChild(best, "bestHit");
        verify(name.truncated, "the name is cut, never the hint");
        compare(hint.x, name.width + Tokens.spaceS);
        compare(hint.x + hint.width, best.width - 2 * Geometry.tilePadding);
        compare(hint.mapToItem(best, 0, hint.height).y, name.mapToItem(best, 0, name.height).y, "in the foot beside the name");
        compare(best.Accessible.name, "Kontrollzentrum für alle Einstellungen des Systems, 2 ungelesen");
        compare(best.Accessible.description, "bester treffer");
    }

    // The preview tile (tiles.md:126–135; rekta.css:175–179).

    function test_a_running_tiles_foot_holds_the_apps_icon_at_20_and_the_title_in_s_on_the_tile_surface_without_a_count() {
        start.windows = [Object.assign(fakeWindow("Rekta Design — docs, a title longer than the tile", 30), { icon: largeIcon })];
        openNow();
        const tile = tilesIn("running")[0];
        const foot = findChild(tile, "foot");
        const icon = findChild(tile, "icon");
        const title = findChild(tile, "title");
        compare(Qt.size(icon.width, icon.height), Qt.size(Geometry.iconSize, Geometry.iconSize));
        tryCompare(findChild(icon, "picture"), "status", Image.Ready);
        compare(findChild(icon, "picture").width, Geometry.iconSize, "a larger picture comes down to 20px");
        compare(icon.mapToItem(tile, 0, 0).x, Geometry.tilePadding);
        compare(title.mapToItem(tile, 0, 0).x, Geometry.tilePadding + Geometry.iconSize + Tokens.spaceS);
        compare(title.mapToItem(tile, title.width, 0).x, tile.width - Geometry.tilePadding);
        compare(foot.height, 2 * Tokens.spaceS + Math.max(Geometry.iconSize, title.height));
        fuzzyCompare(icon.y + icon.height / 2, title.y + title.height / 2, 0.5, "both in the middle of the foot, to the pixel");
        compare(title.font.pixelSize, Tokens.fontSizeS);
        compare(title.font.weight, Tokens.fontWeightRegular);
        compare(title.lineHeight, Tokens.fontSizeS * Tokens.lineHeightCompact);
        compare(title.color, Tokens.color.textPrimary);
        compare(title.lineCount, 1);
        verify(title.truncated, "one line, cut at its end");
        compare(findChild(tile, "count"), null, "the count stands on the app's launch tile");
        compare(findChild(tile, "fill").color, Tokens.color.surface);
        compare(tile.Accessible.name, "Rekta Design — docs, a title longer than the tile");
    }

    function test_the_focus_ring_of_a_running_tile_lies_over_its_preview() {
        start.preview = previewComponent;
        openNow();
        const tile = tilesIn("running")[0];
        const ring = tile.children.find(item => (item as FocusRing) !== null);
        verify(ring.z > findChild(tile, "upper").z);
    }

    // object-fit: cover (rekta.css:177)
    function test_a_preview_in_other_proportions_than_its_place_fills_it_whole_from_its_middle_and_the_rest_is_cut_off() {
        start.preview = previewComponent;
        start.windows = [Object.assign(fakeWindow("wide", 30), {
                pictureSize: Qt.size(4000, 1000)
            }), Object.assign(fakeWindow("landscape", 20), {
                pictureSize: Qt.size(1600, 900)
            }), Object.assign(fakeWindow("portrait", 10), {
                pictureSize: Qt.size(900, 1600)
            }), Object.assign(fakeWindow("odd", 5), {
                pictureSize: Qt.size(641, 361)
            })];
        openNow();
        for (const tile of tilesIn("running")) {
            const upper = findChild(tile, "upper");
            const preview = findChild(tile, "preview");
            const picture = preview.item.pictureSize;
            const what = tile.title;
            compare(preview.item.width, preview.width, what);
            verify(upper.clip, `${what}: what stands out is cut off`);
            verify(preview.x <= 0 && preview.y <= 0, `${what}: from the top leading corner`);
            verify(preview.x + preview.width >= upper.width && preview.y + preview.height >= upper.height, `${what}: to the bottom trailing one`);
            fuzzyCompare(preview.x + preview.width / 2, upper.width / 2, 0.5, `${what}: in the middle across`);
            fuzzyCompare(preview.y + preview.height / 2, upper.height / 2, 0.5, `${what}: in the middle down`);
            fuzzyCompare(preview.width / preview.height, picture.width / picture.height, 0.01, `${what}: in its picture's proportions`);
            verify(preview.width - upper.width <= 1 || preview.height - upper.height <= 1, `${what}: no larger than covers it, rounded up to whole pixels`);
        }
    }

    function test_a_section_scrolls_down_when_its_tiles_are_longer_than_the_screen() {
        start.pinned = Array.from({ length: 40 }, (_, i) => fakeApp(`app ${i}`, 1));
        openNow();
        const section = named("pinned");
        verify(section.contentHeight > section.height);
        mouseWheel(section, 100, 100, 0, -480);
        tryVerify(() => section.contentY > 0);
        compare(named("pivot").currentIndex, 0, "an upright wheel with room inside changes no place");
    }

    function test_clicking_alle_apps_turns_to_that_place() {
        openNow();
        const pivot = named("pivot");
        mouseClick(findChild(pivot, "title-1"));
        compare(pivot.currentIndex, 1);
        tryVerify(() => named("apps").visible && !named("startPlace").visible, 3000);
    }

    function test_a_pinned_tile_of_the_place_turning_out_to_alle_apps_takes_no_press() {
        Prefs.motion = "on";
        openNow();
        tryVerify(() => !start.turning, 3000);
        keyClick(Qt.Key_Right);
        verify(turner.running);
        turner.paused = true;
        turner.elapsed = 30;
        mouseClick(tilesIn("pinned")[1]);
        compare(calls, []);
        verify(start.wanted);
    }

    function test_an_app_tile_of_alle_apps_turning_out_to_the_start_takes_no_press() {
        Prefs.motion = "on";
        openOnAllApps(["Kate", "Konsole"]);
        const tile = letterTile(0);
        keyClick(Qt.Key_Escape);
        verify(turner.running);
        turner.paused = true;
        turner.elapsed = 30;
        mouseClick(tile);
        compare(calls, []);
        verify(start.wanted);
    }

    function test_the_right_arrow_goes_to_alle_apps_and_back_returns() {
        openNow();
        keyClick(Qt.Key_Right);
        compare(named("pivot").currentIndex, 1);
        tryVerify(() => !start.turning, 3000);
        keyClick(Qt.Key_Escape);
        compare(named("pivot").currentIndex, 0, "back goes to the start place first");
        verify(start.wanted);
    }

    function test_closed_from_alle_apps_the_start_opens_again_on_its_start_place() {
        Prefs.motion = "off";
        start.open();
        named("pivot").select(1);
        start.toggle();
        start.toggle();
        compare(named("pivot").currentIndex, 0);
        verify(named("startPlace").visible);
        verify(!named("apps").visible);
    }

    function test_a_swipe_goes_to_alle_apps() {
        openNow();
        const from = Qt.point(start.width - 100, start.height - 100);
        mouseDrag(start, from.x, from.y, -300, 0);
        compare(named("pivot").currentIndex, 1);
    }

    function test_a_sideways_wheel_goes_to_alle_apps_once_per_gesture() {
        Prefs.motion = "on";
        openNow();
        mouseWheel(named("panorama"), 100, 100, -120, 0);
        compare(named("pivot").currentIndex, 1);
        mouseWheel(named("panorama"), 100, 100, 120, 0);
        compare(named("pivot").currentIndex, 1, "within wheel-latch it is still the same gesture");
        wait(Tokens.durationWheelLatch + 50);
        mouseWheel(named("panorama"), 100, 100, 120, 0);
        compare(named("pivot").currentIndex, 0);
    }

    function test_the_parts_come_with_the_glass_and_wait_for_no_window() {
        Prefs.motion = "on";
        start.open();
        verify(start.shown);
        verify(turner.running);
        verify(named("body").visible);
        tryVerify(() => start.phase === "open", 3000);
    }

    // KWin's fade-back fades the whole surface, glass and blur together; a glass that faded itself would stand at p².
    function glassWhole(): bool {
        const glass = findChild(start, "glass");
        return glass.visible && glass.opacity === 1 && Qt.colorEqual(glass.color, Tokens.color.glass);
    }

    function test_the_glass_stands_whole_from_the_opening_and_leaves_the_fade_to_kwin() {
        Prefs.motion = "on";
        start.open();
        verify(glassWhole(), "whole in the frame the windows start to step back");
        tryVerify(() => start.phase === "open", 3000);
        verify(glassWhole());
    }

    function test_the_start_empties_200_ms_after_it_is_closed_with_the_glass_whole_until_then() {
        Prefs.motion = "on";
        openNow();
        tryVerify(() => start.windowsStand() === 1, 2000, "the windows are all the way back");
        keyClick(Qt.Key_Escape);
        const glassOut = named("glassOut");
        fuzzyCompare(glassOut.interval, 200, 5);
        verify(glassOut.running);
        turner.finish();
        verify(!named("body").visible);
        verify(glassWhole(), "the windows come forward under it as KWin fades it");
        compare(closedSpy.count, 0, "the parts are out before the windows are in front");
        glassOut.stop();
        glassOut.triggered();
        compare(closedSpy.count, 1);
        verify(!named("glass").visible);
    }

    function test_a_pressed_tile_still_on_its_way_keeps_the_start_until_it_has_gone_too() {
        Prefs.motion = "on";
        openNow();
        mouseClick(tilesIn("pinned")[0]);
        turner.paused = true;
        named("glassOut").stop();
        named("glassOut").triggered();
        compare(closedSpy.count, 0);
        turner.finish();
        compare(closedSpy.count, 1);
    }

    function test_escape_turns_the_start_out_back_the_way_it_came() {
        Prefs.motion = "on";
        openNow();
        keyClick(Qt.Key_Escape);
        verify(turner.running);
        verify(turner.back);
        verify(turner.pressedTile === null);
        tryVerify(() => closedSpy.count === 1, 3000);
        verify(!start.shown);
        verify(!findChild(start, "glass").visible);
    }

    function test_after_a_press_the_start_turns_out_forward_with_the_pressed_tile_last() {
        Prefs.motion = "on";
        openNow();
        const pressed = tilesIn("pinned")[0];
        mouseClick(pressed);
        verify(turner.running);
        verify(!turner.back);
        compare(turner.pressedTile, pressed);
        const others = turner.leavingTurns.filter(turn => turn.part.item !== pressed);
        const last = turner.leavingTurns.find(turn => turn.part.item === pressed);
        verify(others.every(turn => turn.at <= last.at));
    }

    function test_the_start_holds_the_keyboard_from_opening_until_it_is_closed() {
        Prefs.motion = "on";
        verify(!start.holdsKeyboard);
        start.open();
        verify(start.holdsKeyboard, "the windows step back as it takes the keyboard");
        tryVerify(() => start.phase === "open", 3000);
        keyClick(Qt.Key_Escape);
        verify(!start.holdsKeyboard, "the windows come forward at once");
        tryVerify(() => closedSpy.count === 1, 3000);
        verify(!start.holdsKeyboard);
    }

    // KWin closes every grabbing popup as it takes the keyboard from the Start: until then the app bar's wait.
    function test_a_leaving_start_holds_the_bars_popups_until_kwin_has_taken_its_keyboard() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openNow();
        tryVerify(() => start.Window.active, 2000);
        verify(!start.leavesWithKeyboard, "not while it stands open");
        keyClick(Qt.Key_Escape);
        verify(start.leavesWithKeyboard, "from the moment it leaves");
        turner.paused = true;
        compare(calls, ["activate Rekta Design — docs"]);
        const glassOut = findChild(start, "glassOut");
        glassOut.stop();
        createTemporaryObject(otherSurface, testCase);
        tryVerify(() => !start.Window.active, 2000);
        compare(start.phase, "closing");
        verify(!start.leavesWithKeyboard, "the window has the keyboard");
        compare(takenSpy.count, 0, "the Start handed it on itself");
        turner.finish();
        glassOut.triggered();
        start.Window.window.requestActivate();
        tryVerify(() => start.Window.active, 2000);
    }

    // A busy shell may see its glass go before it learns that KWin gave the window the keyboard.
    function test_a_start_that_asked_a_window_to_take_the_keyboard_holds_the_popups_past_its_close_until_kwin_has() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openNow();
        tryVerify(() => start.Window.active, 2000);
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["activate Rekta Design — docs"]);
        verify(start.leavesWithKeyboard, "closed, and KWin has not acted yet");
        createTemporaryObject(otherSurface, testCase);
        tryVerify(() => !start.Window.active, 2000);
        verify(!start.leavesWithKeyboard);
        start.Window.window.requestActivate();
        tryVerify(() => start.Window.active, 2000);
        verify(!start.leavesWithKeyboard, "that hand-back is over once KWin took the keyboard");
    }

    function test_a_hand_back_kwin_never_acts_on_holds_the_bars_popups_for_a_moment_at_most() {
        start.windows = windowsWithTheDocsActive();
        openNow();
        tryVerify(() => start.Window.active, 2000);
        keyClick(Qt.Key_Escape);
        compare(start.phase, "closed");
        verify(start.leavesWithKeyboard);
        tryVerify(() => !start.leavesWithKeyboard, 3000);
        verify(start.Window.active, "KWin never took the keyboard");
    }

    function test_another_program_taking_the_keyboard_from_a_start_that_leaves_for_an_app_is_told() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openNow();
        tryVerify(() => start.Window.active, 2000);
        mouseClick(tilesIn("pinned")[0]);
        calls = [];
        turner.paused = true;
        verify(start.leavesWithKeyboard);
        createTemporaryObject(otherSurface, testCase);
        tryVerify(() => !start.Window.active, 2000);
        compare(takenSpy.count, 1);
        verify(!start.leavesWithKeyboard);
        compare(calls, [], "no window is asked for it");
        turner.paused = false;
        start.Window.window.requestActivate();
        tryVerify(() => start.Window.active, 2000);
    }

    // The side panel opened as the Start goes: KWin gives it the keyboard before the parts are out.
    function test_a_surface_that_takes_the_keyboard_as_the_start_leaves_keeps_it_when_the_parts_are_out() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openNow();
        tryVerify(() => start.Window.active, 2000);
        keyClick(Qt.Key_Escape);
        compare(calls, ["activate Rekta Design — docs"], "asked before the surface came");
        turner.paused = true;
        const surface = createTemporaryObject(otherSurface, testCase);
        tryVerify(() => !start.Window.active, 2000);
        turner.paused = false;
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls.length, 1, "no window is asked for it again");
        verify(surface.visible);
        start.Window.window.requestActivate();
        tryVerify(() => start.Window.active, 2000);
    }

    // KWin gives a layer surface the keyboard some frames after it shows, and a hand-back asked of KWin before that
    // would reach it after the panel has taken the keyboard.
    function test_a_start_that_leaves_while_the_side_panel_shows_hands_the_keyboard_to_no_window_even_before_the_panel_has_it() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openNow();
        tryVerify(() => start.Window.active, 2000);
        start.panelOpen = true;
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        verify(start.Window.active, "the panel has not taken the keyboard yet");
        compare(calls, [], "the panel is about to take it, so no window is asked for it");
    }

    // The side panel opened over the open Start, and the Start is closed by a shortcut: the panel has the keyboard.
    function test_a_start_closed_while_another_surface_has_the_keyboard_hands_it_to_no_window() {
        start.windows = windowsWithTheDocsActive();
        openNow();
        tryVerify(() => start.Window.active, 2000);
        createTemporaryObject(otherSurface, testCase);
        tryVerify(() => !start.Window.active, 2000);
        start.close(null);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, []);
        start.Window.window.requestActivate();
        tryVerify(() => start.Window.active, 2000);
    }

    function test_a_start_that_opens_again_before_kwin_took_the_keyboard_holds_no_popups() {
        start.windows = windowsWithTheDocsActive();
        openNow();
        tryVerify(() => start.Window.active, 2000);
        keyClick(Qt.Key_Escape);
        compare(start.phase, "closed");
        verify(start.leavesWithKeyboard);
        openNow();
        verify(!start.leavesWithKeyboard);
    }

    function test_a_start_that_closes_with_the_keyboard_no_window_takes_holds_the_popups_no_longer() {
        Prefs.motion = "on";
        openNow();
        tryVerify(() => start.Window.active, 2000);
        keyClick(Qt.Key_Escape);
        verify(start.leavesWithKeyboard);
        tryVerify(() => closedSpy.count === 1, 3000);
        verify(start.Window.active);
        verify(!start.leavesWithKeyboard);
    }

    function test_closed_before_its_parts_came_the_start_hands_over_at_once_and_goes_as_the_windows_are_in_front_again() {
        Prefs.motion = "on";
        start.open();
        // As if the windows had gone 60 ms, before the parts come.
        start.windowsSetOff(0, 1, 60);
        keyClick(Qt.Key_Escape);
        verify(!start.holdsKeyboard);
        const gone = FadeBack.progress(0, 1, 60);
        verify(gone > 0.5 && gone < 0.75, `premise: ${gone}`);
        fuzzyCompare(named("glassOut").interval, gone * FadeBack.duration, 8, "in the share of their time they had gone");
    }

    function test_opened_again_with_its_parts_out_while_the_windows_still_come_forward_it_comes_at_once() {
        Prefs.motion = "on";
        openNow();
        tryVerify(() => start.windowsStand() === 1, 2000);
        keyClick(Qt.Key_Escape);
        turner.finish();
        verify(named("glassOut").running, "premise: the parts are out, the windows come forward");
        start.windowsSetOff(1, 0, 120);
        const stand = start.windowsStand();
        verify(stand > 0.1 && stand < 0.75, `premise: ${stand}`);
        start.open();
        verify(!named("glassOut").running);
        verify(turner.running);
        verify(start.windowsStand() >= stand, "the windows turn round from where they are");
        tryVerify(() => start.windowsStand() === 1, 2000, "and go all the way back again");
        tryVerify(() => start.phase === "open", 3000);
    }

    function test_called_back_while_it_turns_out_a_search_and_the_keyboard_s_window_stay_as_they_were() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openWithApps();
        const back = start.returnTo;
        verify(back !== "", "premise: a window had the keyboard");
        typeNow("k");
        keyClick(Qt.Key_Escape);
        verify(turner.running && start.phase === "closing", "premise");
        start.open();
        compare(named("typed").text, "k");
        verify(start.searching);
        verify(named("typed").activeFocus);
        compare(start.returnTo, back);
        verify(start.holdsKeyboard);
        tryVerify(() => start.phase === "open", 3000);
        tryVerify(() => start.windowsStand() === 1, 2000, "the windows step back again");
        compare(named("typed").text, "k");
    }

    function test_called_back_as_a_window_was_asked_to_take_the_keyboard_it_stays_open_when_that_window_gets_it() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openNow();
        keyClick(Qt.Key_Escape);
        compare(calls, ["activate Rekta Design — docs"], "premise");
        start.toggle();
        start.windowHasKeyboard = true;
        verify(start.wanted, "the window passes through");
        start.windowHasKeyboard = false;
        tryVerify(() => start.phase === "open", 3000);
    }

    function giveTheKeyboardToAnotherSurface(): var {
        const other = createTemporaryObject(otherSurface, testCase);
        tryVerify(() => !start.Window.active, 2000);
        return other;
    }

    function giveTheStartTheKeyboard(other: var) {
        other.visible = false;
        start.Window.window.requestActivate();
        tryVerify(() => start.Window.active, 2000);
    }

    function test_closed_before_it_got_the_keyboard_the_start_hands_it_back_once_when_it_comes_data() {
        return [
            { tag: "while it goes", gone: false, full: false },
            { tag: "after it has gone", gone: true, full: false },
            { tag: "after it has gone, over a full-screen window", gone: true, full: true },
        ];
    }

    function test_closed_before_it_got_the_keyboard_the_start_hands_it_back_once_when_it_comes(data) {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        start.overFullScreen = data.full;
        const other = giveTheKeyboardToAnotherSurface();
        start.toggle();
        start.toggle();
        if (data.gone)
            tryCompare(start, "phase", "closed", 3000);
        compare(calls, [], "it has none to hand back yet");
        giveTheStartTheKeyboard(other);
        tryCompare(testCase, "calls", ["activate Rekta Design — docs"], 1000);
        const again = giveTheKeyboardToAnotherSurface();
        giveTheStartTheKeyboard(again);
        compare(calls, ["activate Rekta Design — docs"], "once");
    }

    function test_the_keyboard_that_comes_before_the_surface_has_risen_over_a_full_screen_window_waits_for_it() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        start.overFullScreen = true;
        const other = giveTheKeyboardToAnotherSurface();
        start.toggle();
        start.toggle();
        const rises = named("surfaceRises");
        verify(rises.running, "premise");
        rises.paused = true;
        giveTheStartTheKeyboard(other);
        compare(calls, []);
        rises.paused = false;
        tryCompare(testCase, "calls", ["activate Rekta Design — docs"], 1000);
    }

    function test_closed_before_it_got_the_keyboard_and_opened_again_the_start_keeps_it() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        const other = giveTheKeyboardToAnotherSurface();
        start.toggle();
        start.toggle();
        tryCompare(start, "phase", "closed", 3000);
        start.toggle();
        giveTheStartTheKeyboard(other);
        tryCompare(start, "phase", "open", 3000);
        compare(calls, []);
    }

    function test_called_back_without_the_keyboard_and_closed_again_the_start_hands_it_back_when_it_comes() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openNow();
        keyClick(Qt.Key_Escape);
        turner.paused = true;
        const other = giveTheKeyboardToAnotherSurface();
        calls = [];
        verify(turner.running, "premise");
        start.toggle();
        start.toggle();
        compare(calls, []);
        giveTheStartTheKeyboard(other);
        tryCompare(testCase, "calls", ["activate Rekta Design — docs"], 1000);
    }

    function test_closed_after_another_surface_took_the_keyboard_the_start_never_hands_it_back() {
        start.windows = windowsWithTheDocsActive();
        openNow();
        const other = giveTheKeyboardToAnotherSurface();
        start.toggle();
        compare(start.phase, "closed");
        giveTheStartTheKeyboard(other);
        compare(calls, []);
    }

    function test_opened_again_as_the_surface_rises_over_a_full_screen_window_the_start_keeps_the_keyboard() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        start.overFullScreen = true;
        openNow();
        keyClick(Qt.Key_Escape);
        turner.finish();
        verify(named("glassOut").running && named("surfaceRises").running, "premise");
        start.open();
        tryCompare(start, "phase", "open", 3000);
        compare(calls, []);
    }

    function test_opened_again_with_its_parts_out_and_no_window_active_the_start_still_knows_who_had_the_keyboard() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openNow();
        start.windows.forEach(window => window.active = false);
        keyClick(Qt.Key_Escape);
        turner.finish();
        verify(named("glassOut").running, "premise");
        start.open();
        compare(start.returnTo, "Rekta Design — docs");
    }

    // Pinned apps alone, which say whether the turn still ran when they were launched.
    function pinnedAppsThatTellTheTurn(): var {
        return ["systemsettings", "dolphin", "konsole"].map(name => Object.assign(fakeApp(name, 1), {
                launch: () => testCase.calls = [...testCase.calls, `launch ${name}${testCase.turner.running ? " amid the turn" : ""}`]
            }));
    }

    // The Start opening without windows, its parts turning in, the turn held a little way in.
    function holdTheOpeningTurn() {
        start.windows = [];
        start.pinned = pinnedAppsThatTellTheTurn();
        start.open();
        tryVerify(() => turner.running, 2000);
        turner.paused = true;
        turner.elapsed = 20;
    }

    function test_the_start_opens_with_no_tile_in_focus_so_none_shows_a_ring_or_holds_its_news() {
        Prefs.motion = "on";
        start.windows = [];
        start.open();
        verify(start.activeFocus);
        verify(tilesIn("pinned").every(tile => !tile.focus));
        tryVerify(() => start.phase === "open", 3000);
        verify(tilesIn("pinned").every(tile => !tile.activeFocus && !tile.held));
    }

    function test_meta_down_and_enter_at_once_launch_the_first_tile_well_within_400_ms() {
        Prefs.motion = "on";
        start.windows = [];
        start.pinned = pinnedAppsThatTellTheTurn();
        const opened = Date.now();
        start.open();
        keyClick(Qt.Key_Down);
        verify(turner.running, "the parts come on");
        verify(tilesIn("pinned")[0].activeFocus);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch systemsettings amid the turn"]);
        verify(!start.wanted);
        verify(Date.now() - opened < 400, `${Date.now() - opened} ms`);
    }

    function test_the_right_arrow_while_the_start_turns_in_goes_to_alle_apps() {
        Prefs.motion = "on";
        holdTheOpeningTurn();
        keyClick(Qt.Key_Right);
        compare(named("pivot").currentIndex, 1);
        verify(start.wanted);
        turner.paused = false;
        tryVerify(() => named("apps").visible && !start.turning, 3000);
    }

    function test_arrows_move_the_focus_while_the_start_turns_in_and_enter_launches_once() {
        Prefs.motion = "on";
        holdTheOpeningTurn();
        const pinned = tilesIn("pinned");
        keyClick(Qt.Key_Down);
        verify(pinned[0].activeFocus);
        keyClick(Qt.Key_Right);
        verify(pinned[1].activeFocus);
        verify(turner.arrivingTurns.length > 0 && start.phase === "opening", "the turn runs on");
        keyClick(Qt.Key_Return);
        compare(calls, ["launch dolphin amid the turn"]);
        compare(turner.pressedTile, pinned[1], "it turns out forward with the tile last");
        verify(!turner.back);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch dolphin amid the turn"], "once");
        turner.paused = false;
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_space_on_a_tile_while_the_start_turns_in_shows_no_press_and_launches_it_as_it_comes_up() {
        Prefs.motion = "on";
        holdTheOpeningTurn();
        keyClick(Qt.Key_Down);
        const tile = tilesIn("pinned")[0];
        keyPress(Qt.Key_Space);
        verify(!tile.pressed, "no press shows while it turns, as rekta.js press() shows none");
        compare(calls, []);
        keyRelease(Qt.Key_Space);
        compare(calls, ["launch systemsettings amid the turn"]);
        turner.paused = false;
    }

    function test_a_press_while_the_start_comes_launches_once_the_tile_sinking_only_then_in_its_centre() {
        Prefs.motion = "on";
        holdTheOpeningTurn();
        const tile = tilesIn("pinned")[2];
        turner.elapsed = 300;
        verify(turner.running);
        // The grid has laid the tiles out where the press lands.
        waitForRendering(start);
        mousePress(tile, tile.width * 0.6, tile.height * 0.4);
        verify(!tile.pressed, "no press shows while it turns, as rekta.js press() shows none");
        mouseRelease(tile, tile.width * 0.6, tile.height * 0.4);
        compare(calls, ["launch konsole amid the turn"]);
        compare(turner.pressedTile, tile);
        verify(tile.pressed);
        compare(Qt.point(tile.pressX, tile.pressY), Qt.point(0, 0));
        mouseClick(tilesIn("pinned")[0]);
        compare(calls, ["launch konsole amid the turn"], "once");
        turner.paused = false;
    }

    function test_a_press_while_the_start_stands_sinks_where_it_lands() {
        start.windows = [];
        openNow();
        const tile = tilesIn("pinned")[2];
        mousePress(tile, tile.width - 4, 4);
        verify(tile.pressed);
        verify(tile.pressX > 0 && tile.pressY < 0);
        mouseRelease(tile, tile.width - 4, 4);
    }

    function test_while_the_start_turns_out_a_tile_takes_no_key_or_press() {
        Prefs.motion = "on";
        openNow();
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Escape);
        verify(turner.running);
        keyClick(Qt.Key_Return);
        mouseClick(tilesIn("pinned")[0]);
        compare(calls, []);
    }

    function test_escape_while_the_start_turns_to_alle_apps_goes_back_to_the_start_place() {
        Prefs.motion = "on";
        openNow();
        keyClick(Qt.Key_Right);
        verify(start.turning);
        keyClick(Qt.Key_Escape);
        compare(named("pivot").currentIndex, 0);
        verify(start.wanted);
        tryVerify(() => named("startPlace").visible && !start.turning, 3000);
    }

    function test_turning_to_alle_apps_arrows_and_enter_act_amid_the_turn() {
        Prefs.motion = "on";
        start.apps = ["ark", "Blender", "konsole"].map(name => installedApp(name));
        openNow();
        named("pivot").select(1);
        turner.paused = true;
        turner.elapsed = turner.handOverAt + 20;
        verify(turner.handedOver);
        verify(start.letterTiles().every(tile => !tile.activeFocus), "no app has the focus as the place shows");
        keyClick(Qt.Key_Down);
        verify(letterTile(0).activeFocus);
        // The three share one section, a single column: Blender lies below ark.
        keyClick(Qt.Key_Down);
        verify(letterTile(1).activeFocus);
        verify(turner.running, "the turn runs on");
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Blender"]);
        turner.paused = false;
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_down_while_the_start_place_still_turns_out_toward_alle_apps_ends_the_turn_and_goes_to_the_first_app() {
        Prefs.motion = "on";
        start.apps = ["ark", "Blender", "konsole"].map(name => installedApp(name));
        openNow();
        named("pivot").select(1);
        verify(!turner.handedOver);
        keyClick(Qt.Key_Down);
        verify(!start.turning);
        verify(named("apps").visible);
        verify(letterTile(0).activeFocus);
    }

    function test_closed_during_the_opening_the_start_goes_out_from_where_it_is() {
        Prefs.motion = "on";
        start.open();
        tryVerify(() => turner.running, 2000);
        keyClick(Qt.Key_Escape);
        verify(!start.wanted);
        verify(turner.leavingTurns.length > 0, "it goes from where it is");
        verify(findChild(start, "glassOut").running, "the glass goes with the parts");
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_the_start_takes_input_from_opening_until_it_starts_to_leave() {
        Prefs.motion = "on";
        verify(!start.takesInput, "not while closed");
        start.open();
        verify(start.takesInput, "while it opens");
        tryVerify(() => start.phase === "open", 3000);
        verify(start.takesInput);
        keyClick(Qt.Key_Escape);
        compare(start.phase, "closing");
        verify(!start.takesInput, "from the moment it leaves, until it has gone");
        tryVerify(() => closedSpy.count === 1, 3000);
        verify(!start.takesInput);
    }

    function test_opening_again_while_closing_takes_input_again() {
        Prefs.motion = "on";
        openNow();
        keyClick(Qt.Key_Escape);
        verify(!start.takesInput);
        start.open();
        verify(start.takesInput);
    }

    function test_opening_again_while_closing_ends_the_close_and_comes_back() {
        Prefs.motion = "on";
        openNow();
        keyClick(Qt.Key_Escape);
        start.open();
        verify(start.wanted);
        verify(!named("glassOut").running);
        tryVerify(() => start.phase === "open", 3000);
        compare(closedSpy.count, 0);
        verify(glassWhole());
    }

    function test_under_reduced_motion_the_start_stands_and_goes_at_once() {
        Prefs.motion = "off";
        start.open();
        compare(start.phase, "open");
        verify(named("body").visible);
        verify(glassWhole());
        keyClick(Qt.Key_Escape);
        compare(start.phase, "closed");
        compare(closedSpy.count, 1);
    }

    function test_the_mouse_s_back_button_closes_the_start() {
        openNow();
        mouseClick(start, start.width - 50, 50, Qt.BackButton);
        verify(!start.wanted);
    }

    function test_a_finger_tap_does_not_go_back_from_alle_apps_and_leaves_the_start_open() {
        openOnAllApps(appNames(3));
        const title = findChild(named("pivot"), "title-0");
        const at = title.mapToItem(start, title.width / 2, title.height / 2);
        const touch = touchEvent(start);
        touch.press(0, start, at.x, at.y).commit();
        touch.release(0, start, at.x, at.y).commit();
        verify(start.wanted, "a tap on the title does not close the Start");
        compare(named("pivot").currentIndex, 0);
    }

    function test_arrows_move_the_focus_through_the_tiles_and_the_ring_shows_only_then() {
        start.width = 1200;
        openNow();
        const running = tilesIn("running");
        const pinned = tilesIn("pinned");
        mouseClick(pinned[2]);
        verify(!pinned[2].activeFocus, "a click gives no focus");
        calls = [];
        Prefs.motion = "off";
        start.open();
        keyClick(Qt.Key_Down);
        verify(running[0].activeFocus);
        keyClick(Qt.Key_Down);
        verify(running[1].activeFocus, "down the section's own tiles");
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Right);
        verify(pinned[0].activeFocus, "across the sections, to the tile in line");
        keyClick(Qt.Key_Right);
        verify(pinned[1].activeFocus);
        keyClick(Qt.Key_Right);
        verify(pinned[2].activeFocus);
        keyClick(Qt.Key_Left);
        verify(pinned[1].activeFocus);
        keyClick(Qt.Key_Left);
        keyClick(Qt.Key_Left);
        verify(running[0].activeFocus, "back across the sections");
        keyClick(Qt.Key_Up);
        verify(named("sectionStrip").activeFocus, "up from the first row reaches the strip");
        keyClick(Qt.Key_Up);
        verify(named("pivot").activeFocus, "up from the strip reaches the pivot");
    }

    function test_right_past_the_last_tile_of_a_row_goes_to_alle_apps() {
        openNow();
        keyClick(Qt.Key_Down);
        for (let i = 0; i < 3; i++)
            keyClick(Qt.Key_Right);
        verify(tilesIn("pinned")[2].activeFocus);
        keyClick(Qt.Key_Right);
        compare(named("pivot").currentIndex, 1);
    }

    function test_a_tile_that_takes_the_focus_scrolls_into_view() {
        start.pinned = Array.from({ length: 40 }, (_, i) => fakeApp(`app ${i}`, 1));
        openNow();
        const section = named("pinned");
        // The first tile of the tenth row, below the screen.
        const last = tilesIn("pinned")[36];
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Right);
        for (let i = 0; i < 9; i++)
            keyClick(Qt.Key_Down);
        verify(last.activeFocus);
        const top = last.mapToItem(section, 0, 0).y;
        verify(top >= 0 && top + last.height <= section.height, `whole in view at ${top}`);
    }

        function test_the_start_opens_again_with_no_tile_in_focus() {
        openNow();
        keyClick(Qt.Key_Down);
        verify(tilesIn("running")[0].activeFocus);
        Prefs.motion = "off";
        keyClick(Qt.Key_Escape);
        start.open();
        verify(start.activeFocus);
        verify(tilesIn("running").concat(tilesIn("pinned")).every(tile => !tile.focus));
    }

    function test_in_alle_apps_enter_presses_no_tile_of_the_start_place() {
        Prefs.motion = "off";
        start.open();
        waitForRendering(start);
        keyClick(Qt.Key_Down);
        for (let i = 0; i < 4; i++)
            keyClick(Qt.Key_Right);
        compare(named("pivot").currentIndex, 1);
        keyClick(Qt.Key_Return);
        compare(calls, []);
        verify(start.wanted);
    }

    function test_enter_presses_the_tile_in_focus() {
        Prefs.motion = "off";
        start.open();
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(calls, ["activate Rekta Design — docs"]);
    }

    function installedApp(name: string): var {
        return {
            id: `org.example.${name}`,
            name: name,
            genericName: "",
            keywords: [],
            exec: name,
            icon: testCase.pinkIcon,
            launch: () => testCase.calls = [...testCase.calls, `launch ${name}`]
        };
    }

    // The Start open on "alle apps" with these apps, at once.
    function openOnAllApps(names: var) {
        start.apps = names.map(name => installedApp(name));
        const motion = Prefs.motion;
        Prefs.motion = "off";
        start.open();
        named("pivot").select(1);
        Prefs.motion = motion;
        waitForRendering(start);
    }

    function letterTile(index: int): var {
        return start.letterTiles()[index];
    }

    function appNames(count: int): var {
        return Array.from({ length: count }, (_, i) => `app ${String(i).padStart(2, "0")}`);
    }

    function test_before_the_apps_are_known_alle_apps_loads_and_without_any_it_says_so() {
        Prefs.motion = "off";
        start.open();
        named("pivot").select(1);
        verify(named("appsBusy").busy);
        compare(named("appsLine"), null, "no line to run on: the loading line runs along the region's top");
        verify(!named("noApps").visible);
        start.apps = [];
        verify(!named("appsBusy").busy);
        const sentence = named("noApps");
        verify(sentence.visible);
        compare(sentence.text, "keine apps installiert.");
        compare(sentence.color, Tokens.color.textContrastHigh);
        const panorama = named("appsPanorama");
        const place = named("apps");
        const top = named("appsBusy").mapToItem(place, 0, 0);
        compare(top, Qt.point(panorama.inset, panorama.y + Tokens.spaceXl), "where the first section would stand");
        compare(sentence.mapToItem(place, 0, 0), Qt.point(top.x, top.y + Tokens.spaceM), "the sentence where the content would start");
    }

    function test_pressing_an_app_launches_it_once_and_the_start_goes_forward_with_it_last() {
        Prefs.motion = "on";
        openOnAllApps(["ark", "Blender", "konsole"]);
        const pressed = letterTile(1);
        mouseClick(pressed);
        compare(calls, ["launch Blender"]);
        verify(turner.running);
        verify(!turner.back, "forward");
        compare(turner.pressedTile, pressed);
        const others = turner.leavingTurns.filter(turn => turn.part.item !== pressed);
        const last = turner.leavingTurns.find(turn => turn.part.item === pressed);
        verify(others.every(turn => turn.at <= last.at), "the pressed tile last");
        mouseClick(letterTile(2));
        compare(calls, ["launch Blender"], "once");
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_after_an_app_launch_the_window_that_had_the_keyboard_is_not_activated() {
        start.windows = windowsWithTheDocsActive();
        openOnAllApps(["ark"]);
        mouseClick(letterTile(0));
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["launch ark"]);
    }

    function test_going_to_alle_apps_moves_its_sections_in_view_whole_and_none_beyond_the_edge() {
        Prefs.motion = "on";
        start.apps = [].concat(...["a", "b", "c", "d", "e", "f", "g", "h"].map(letter => Array.from({ length: 30 }, (_, i) => installedApp(`${letter}${i}`))));
        openNow();
        named("pivot").select(1);
        tryVerify(() => turner.arrivingTurns.length > 0, 3000);
        const parts = turner.arrivingTurns.map(turn => turn.part.item).filter(item => item !== named("appsStrip"));
        tryVerify(() => !start.turning, 3000);
        const sections = named("appsPanorama").sectionItems();
        const shown = sections.filter(section => section.mapToItem(null, 0, 0).x < start.width);
        verify(shown.length > 1 && shown.length < sections.length, `premise: ${shown.length} of ${sections.length}`);
        compare(parts, shown.map(section => section.scroller));
    }

    function test_under_reduced_motion_alle_apps_stands_at_once() {
        openNow();
        start.apps = [installedApp("ark")];
        Prefs.motion = "off";
        named("pivot").select(1);
        verify(named("apps").visible);
        verify(!start.turning);
        compare(letterTile(0).opacity, 1);
    }

    function test_a_swipe_over_a_tile_of_the_start_place_goes_to_alle_apps_and_presses_nothing() {
        openNow();
        mouseDrag(tilesIn("pinned")[0], 60, 60, -200, 0);
        compare(named("pivot").currentIndex, 1);
        compare(calls, []);
    }

    function test_an_upright_drag_over_the_tiles_scrolls_their_section() {
        start.pinned = Array.from({ length: 40 }, (_, i) => fakeApp(`app ${i}`, 1));
        openNow();
        const section = named("pinned");
        mouseDrag(section, 60, section.height - 60, 0, -300);
        tryVerify(() => !section.moving, 3000);
        verify(section.contentY > 0, `scrolled to ${section.contentY}`);
        compare(calls, []);
        compare(named("pivot").currentIndex, 0);
    }

    function searchableApp(name: string, genericName: string, keywords: var): var {
        return Object.assign(installedApp(name), {
            genericName: genericName,
            keywords: keywords
        });
    }

    // A–Z, as the app model gives them.
    function searchableApps(): var {
        return [
            searchableApp("Dateien", "Dateiverwaltung", ["files"]),
            searchableApp("Filelight", "Disk Usage", ["disk"]),
            searchableApp("Firefox", "Web Browser", ["internet", "web"]),
            searchableApp("Kate", "Text Editor", ["text"]),
            searchableApp("Konsole", "Terminal", ["terminal", "shell"]),
            searchableApp("KWrite", "Text Editor", ["text"])
        ];
    }

    // The Start open on its start place with the searchable apps, at once.
    function openWithApps() {
        start.apps = searchableApps();
        openNow();
    }

    // Types without motion, so the search stands as soon as its hits have followed.
    function typeNow(text: string) {
        const motion = Prefs.motion;
        Prefs.motion = "off";
        for (const character of text)
            keyClick(character);
        hitsFollowed();
        Prefs.motion = motion;
        waitForRendering(start);
    }

    // The hits follow what was typed from the frame after the one that shows it.
    function hitsFollowed() {
        hitsFollowedIn(start);
    }

    function hitsFollowedIn(sheet: var) {
        tryVerify(() => !findChild(sheet, "hitsFollow").running, 10000);
    }

    function saveSearchImage(sheet: var, backdrop: var, file: string) {
        hitsFollowedIn(sheet);
        waitForRendering(backdrop);
        grabImage(backdrop).save(file);
    }

    // Holds back the frame the hits wait for, as a busy machine may, so the next key comes before they follow.
    function holdHits() {
        named("hitsFollow").target = null;
    }

    function letHitsFollow() {
        const window = start.Window.window;
        named("hitsFollow").target = window;
        window.update();
        hitsFollowed();
    }

    function hitNames(): var {
        return start.hitTiles().map(tile => findChild(tile, "name").text);
    }

    function motionsOf(items: var): var {
        return named("presence").moving.filter(motion => items.includes(motion.item));
    }

    // Notes each motion the Presence starts from now on as it starts, so one that has landed before the test looks still
    // counts.
    function noteMotions(): var {
        const presence = named("presence");
        const noted = [];
        presence.movingChanged.connect(() => presence.moving.filter(motion => !noted.some(seen => seen.motion === motion)).forEach(motion => noted.push({
                        motion: motion,
                        item: motion.item,
                        from: motion.from,
                        to: motion.to,
                        duration: motion.duration,
                        curve: motion.curve,
                        shown: motion.item?.visible ?? false
                    })));
        return noted;
    }

    function notedMotionsOf(noted: var, items: var): var {
        return noted.filter(motion => items.includes(motion.item));
    }

    function test_a_letter_shows_what_was_typed_as_the_title_with_suche_beside_it_where_the_pivot_stood() {
        openWithApps();
        typeNow("fi");
        verify(!named("pivot").visible);
        verify(!named("startPlace").visible);
        const title = named("searchTitle");
        const typed = named("typed");
        const suche = named("suche");
        compare(Qt.point(title.x, title.y), Qt.point(named("pivot").x, named("pivot").y));
        compare(typed.text, "fi");
        compare(typed.font.pixelSize, findChild(named("pivot"), "word").font.pixelSize, "the pivot's active size");
        compare(typed.font.weight, Tokens.fontWeightLight);
        compare(typed.color, Tokens.color.textPrimary);
        compare(suche.text, "suche");
        compare(suche.font.pixelSize, Math.round(named("pivot").inactiveSize));
        compare(suche.color, Tokens.color.textContrastHigh, "an inactive title on glass");
        compare(suche.x, typed.width + Tokens.spaceL);
        compare(suche.y + suche.baselineOffset, typed.y + typed.baselineOffset, "on one baseline");
        const word = findChild(named("pivot"), "word");
        const baselineOf = item => item.mapToItem(start, 0, item.baselineOffset).y;
        compare(baselineOf(typed), baselineOf(word), "the pivot's");
    }

    function test_a_title_too_long_for_the_search_keeps_its_size_and_is_cut_at_its_edge() {
        openWithApps();
        typeNow("firefox firefox firefox firefox firefox firefox");
        const title = named("searchTitle");
        compare(named("typed").font.pixelSize, findChild(named("pivot"), "word").font.pixelSize);
        verify(named("typed").width > title.width);
        compare(title.width, start.searchWidth);
        verify(title.clip);
    }

    function test_the_apps_that_match_stand_in_the_column_s_grid_the_best_first_as_a_wide_tile_and_the_rest_as_one_unit_tiles() {
        openWithApps();
        typeNow("fi");
        compare(hitNames(), ["Filelight", "Firefox"]);
        compare(rowTexts("apps"), ["Dateien"], "by its keyword");
        const tiles = start.hitTiles();
        compare(Qt.size(tiles[0].width, tiles[0].height), Qt.size(2 * Tokens.tileUnit + Tokens.spaceS, Tokens.tileUnit));
        compare(Qt.size(tiles[1].width, tiles[1].height), Qt.size(Tokens.tileUnit, Tokens.tileUnit));
        compare(tiles[1].x - tiles[0].x, 2 * (Tokens.tileUnit + Tokens.spaceS));
        compare(named("hits").mapToItem(start, 0, 0), Qt.point(Tokens.spaceXl, named("pivot").height + Tokens.spaceXl));
        compare(findChild(tiles[0], "icon").source.toString(), pinkIcon);
    }

    function test_the_search_s_hits_end_space_xl_above_the_end_of_its_scroll_as_a_section_does() {
        openWithApps();
        typeNow("fi");
        compare(rowTexts("apps"), ["Dateien"]);
        const results = named("results");
        const rows = findChild(results, "rows");
        tryVerify(() => rows.height > 0, 1000, "the rows are laid out");
        compare(results.contentHeight, rows.y + rows.height + Tokens.spaceXl);
    }

    function test_without_a_match_a_sentence_where_the_content_would_start_says_so() {
        openWithApps();
        typeNow("q");
        compare(hitNames(), []);
        const sentence = findChild(named("noHits"), "sentence");
        verify(sentence.visible);
        compare(sentence.text, "nichts zum hingehen oder ausführen passt zu „q“.");
        compare(sentence.color, Tokens.color.textContrastHigh);
        compare(named("noHits").y, Tokens.spaceXl);
        compare(findChild(named("noHits"), "line"), null);
        compare(sentence.y, Tokens.spaceM);
    }

    // The searchable apps and four more that "k" finds, A–Z: seven hits, more than six units hold in a row.
    function manyKApps(): var {
        return [
            ...searchableApps(),
            searchableApp("KCalc", "Scientific Calculator", ["calculator"]),
            searchableApp("KDE Connect", "Device Synchronization", ["phone"]),
            searchableApp("Kdenlive", "Video Editor", ["video"]),
            searchableApp("Krita", "Digital Painting", ["paint"])
        ].sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase()));
    }

    // The Start at `width` × `height`, open with those apps and a window "k" finds, searching for `text`.
    function searchAt(width: real, height: real, text: string) {
        start.width = width;
        start.height = height;
        start.apps = manyKApps();
        start.webSearch = "https://search.example/?q=\\{@}";
        openNow();
        typeNow(text);
    }

    // The search's parts: its title, the hits, the rows and the sentence for no match.
    function searchParts(): var {
        return [named("searchTitle"), ...start.hitTiles(), ...start.searchRows(), named("noHits")];
    }

    // Whether an item lies whole between the sections' edges, as far in from either side of the Start as the strips.
    function withinTheEdges(item: Item): bool {
        const left = item.mapToItem(start, 0, 0).x;
        return left >= start.stripInset - 0.001 && left + item.width <= start.width - start.stripInset + 0.001;
    }

    function outsideTheEdges(): var {
        return searchParts().filter(part => !withinTheEdges(part)).map(part => `${part.objectName} ${part.text ?? part.name ?? ""}`);
    }

    function test_compact_the_search_takes_the_width_between_the_sections_edges_and_its_grid_stretches_as_theirs_three_columns_at_720() {
        searchAt(720, 1280, "k");
        verify(!named("panorama").sideways);
        const edges = 720 - 2 * Tokens.spaceM;
        const cell = (edges - 2 * Tokens.spaceS) / 3;
        compare(cell, 224);
        compare([named("searchTitle").width, named("hits").width, named("rows").width, named("noHits").width], [edges, edges, edges, edges]);
        const tiles = start.hitTiles();
        compare(tiles.length, 2, "one row");
        compare(named("hits").across, 3);
        compare(Qt.rect(tiles[0].x, tiles[0].y, tiles[0].width, tiles[0].height), Qt.rect(0, 0, 2 * cell + Tokens.spaceS, Tokens.tileUnit), "the best hit over two columns");
        compare(Qt.rect(tiles[1].x, tiles[1].y, tiles[1].width, tiles[1].height), Qt.rect(2 * (cell + Tokens.spaceS), 0, cell, Tokens.tileUnit), "stretched to the edge");
        compare(rowTexts("apps"), ["KDE Connect", "Kdenlive", "Konsole", "Krita", "KWrite"], "the names past the row");
        compare(rowTexts("fenster"), ["konsole: build", "Rekta Design — docs"], "the windows' rows");
        compare(outsideTheEdges(), []);
        start.query = "";
        typeNow("q");
        verify(findChild(named("noHits"), "sentence").visible);
        compare(start.searchRows().length, 1, "the web's way on");
        compare(outsideTheEdges(), []);
    }

    function test_sideways_the_search_is_as_many_whole_tile_units_as_fit_between_the_edges_at_most_six() {
        searchAt(1920, 1080, "k");
        const units = count => count * Tokens.tileUnit + (count - 1) * Tokens.spaceS;
        compare([named("searchTitle").width, named("hits").width, named("rows").width], [units(6), units(6), units(6)]);
        const tiles = start.hitTiles();
        verify(tiles.slice(1).every(tile => tile.width === Tokens.tileUnit && tile.height === Tokens.tileUnit), "fixed cells");
        compare(tiles[4].mapToItem(named("hits"), 0, 0), Qt.point(units(6) - Tokens.tileUnit, 0), "six units in a row");
        start.width = 1080;
        start.height = 1920;
        verify(named("panorama").sideways);
        compare(units(5), 882);
        compare([named("searchTitle").width, named("hits").width, named("rows").width, named("noHits").width], [units(5), units(5), units(5), units(5)]);
        const narrower = start.hitTiles();
        compare(narrower.length, 4, "still one row");
        compare(narrower[3].mapToItem(named("hits"), 0, 0), Qt.point(units(5) - Tokens.tileUnit, 0), "five units in a row");
        compare(rowTexts("apps"), ["Konsole", "Krita", "KWrite"], "the tile past the row became the first row");
        verify(narrower.slice(1).every(tile => tile.width === Tokens.tileUnit), "never wider tiles");
        compare(outsideTheEdges(), []);
        start.width = 2 * Tokens.spaceXl + units(6);
        compare(named("hits").width, units(6), "six units from 1156 on");
        start.width -= 1;
        compare(named("hits").width, units(5));
    }

    function test_from_720_to_1600_wide_no_part_of_the_search_runs_past_the_sections_edges() {
        searchAt(720, 1000, "k");
        compare(start.hitTiles().length, 2);
        const results = named("results");
        for (let width = 720; width <= 1600; width++) {
            start.width = width;
            compare(outsideTheEdges(), [], `at ${width}`);
            verify(results.x >= 0 && results.x + results.width <= width, `the hits' view inside the Start at ${width}`);
        }
        compare(named("hits").across, 6, "at most six");
    }

    function test_typing_on_or_erasing_changes_the_hits_and_a_digit_or_a_space_types_on() {
        openWithApps();
        typeNow("k");
        compare(hitNames(), ["Kate", "Konsole", "KWrite"]);
        typeNow("o");
        compare(hitNames(), ["Konsole"]);
        Prefs.motion = "off";
        keyClick(Qt.Key_Backspace);
        hitsFollowed();
        compare(hitNames(), ["Kate", "Konsole", "KWrite"]);
        keyClick(Qt.Key_Space);
        compare(start.query, "k ");
        hitsFollowed();
        compare(hitNames(), ["Kate", "Konsole", "KWrite"], "space around the text does not count");
        keyClick(Qt.Key_5);
        compare(start.query, "k 5");
        hitsFollowed();
        compare(hitNames(), []);
    }

    function test_a_shortcut_a_space_or_a_sign_no_calculation_starts_with_starts_no_search() {
        openWithApps();
        keyClick(Qt.Key_K, Qt.ControlModifier);
        keyClick(Qt.Key_Space);
        keyClick("*");
        keyClick(")");
        compare(start.query, "");
        verify(named("pivot").visible);
    }

    function test_a_digit_a_bracket_or_a_minus_starts_a_search_as_a_calculation_starts_with_them() {
        openWithApps();
        for (const character of ["5", "(", "-"]) {
            typeNow(character);
            compare(start.query, character);
            verify(!named("pivot").visible, `${character} shows the search`);
            Prefs.motion = "off";
            start.query = "";
            Prefs.motion = "system";
        }
    }

    function test_the_locale_s_decimal_separator_starts_a_search_and_a_full_stop_beside_it_does_not() {
        start.decimalPoint = ",";
        openWithApps();
        keyClick(".");
        compare(start.query, "");
        verify(named("pivot").visible);
        typeNow(",");
        compare(start.query, ",");
        verify(!named("pivot").visible);
    }

    function test_enter_presses_the_first_hit_in_its_centre_launches_it_once_and_turns_the_start_out_forward_with_it_last() {
        Prefs.motion = "on";
        openWithApps();
        typeNow("ko");
        const first = start.hitTiles()[0];
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Konsole"]);
        verify(turner.running);
        verify(!turner.back, "forward");
        compare(turner.pressedTile, first);
        verify(first.pressed);
        compare(Qt.point(first.pressX, first.pressY), Qt.point(0, 0), "in its centre");
        const last = turner.leavingTurns.find(turn => turn.part.item === first);
        verify(turner.leavingTurns.every(turn => turn.at <= last.at), "the pressed tile last");
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Konsole"], "once");
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_a_hit_in_focus_launches_once_however_often_it_is_pressed_while_the_start_turns_out() {
        Prefs.motion = "on";
        openWithApps();
        typeNow("ko");
        keyClick(Qt.Key_Down);
        const hit = start.hitTiles()[0];
        verify(hit.activeFocus);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Konsole"]);
        verify(turner.running);
        keyClick(Qt.Key_Return);
        mouseClick(hit);
        compare(calls, ["launch Konsole"], "once");
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_arrows_move_through_the_hits_and_enter_or_space_presses_the_one_in_focus() {
        Prefs.motion = "on";
        openWithApps();
        typeNow("k");
        const tiles = start.hitTiles();
        keyClick(Qt.Key_Down);
        verify(tiles[0].activeFocus);
        keyClick(Qt.Key_Right);
        verify(tiles[1].activeFocus);
        keyClick(Qt.Key_Up);
        verify(named("typed").activeFocus, "a search has no pivot; up goes to its line");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Konsole"]);
        tryVerify(() => closedSpy.count === 1, 3000);
        openNow();
        typeNow("k");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Right);
        verify(start.hitTiles()[2].activeFocus, "nor alle apps to go right to");
        keyClick(Qt.Key_Space);
        compare(calls, ["launch Konsole", "launch KWrite"]);
        compare(start.query, "k", "the space pressed the tile and typed nothing");
    }

    function test_the_first_hit_is_a_wide_tile_with_the_enter_key_and_bester_treffer_and_the_rest_are_single() {
        openWithApps();
        typeNow("k");
        const tiles = start.hitTiles();
        compare(tiles.length, 3);
        compare(tiles[0].columns, 2);
        compare(tiles[0].rows, 1);
        verify(tiles[0].best);
        const hint = findChild(tiles[0], "bestHit");
        verify(hint.visible);
        compare(findChild(hint, "key").text, "Enter");
        compare(hint.children[1].text, "bester treffer");
        verify(hint.x >= findChild(tiles[0], "name").width, "after the name");
        verify(hint.x + hint.width <= tiles[0].width, "inside the tile");
        for (const tile of tiles.slice(1)) {
            compare(tile.columns, 1);
            verify(!findChild(tile, "bestHit").visible);
        }
        compare(tiles[1].x, 2 * (Tokens.tileUnit + Tokens.spaceS), "the next hit follows the wide one");
    }

    function test_under_more_contrast_the_best_hit_wears_the_ring_while_the_line_has_the_focus_also_after_a_press() {
        openWithApps();
        typeNow("k");
        const [best, next] = start.hitTiles();
        mouseClick(findChild(start, "line"));
        verify(!findChild(best, "entryRing").visible, "at normal contrast its words say it");
        Prefs.contrast = "more";
        verify(findChild(best, "entryRing").visible);
        verify(!findChild(next, "entryRing").visible, "Enter takes only the best");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Right);
        verify(next.activeFocus && !findChild(best, "entryRing").visible, "Enter takes the tile in focus now");
    }

    function test_under_more_contrast_the_best_row_wears_the_ring_while_the_line_has_the_focus() {
        openWithEverything();
        typeNow("e");
        Prefs.contrast = "more";
        const rings = start.searchRows().map(row => findChild(row, "entryRing").visible);
        verify(rings.length > 1);
        compare(rings.filter(shown => shown).length, 1);
        verify(rings[0]);
    }

    function test_enter_from_the_line_starts_exactly_the_marked_best_hit_and_arrows_move_on_from_it() {
        openWithApps();
        typeNow("k");
        const tiles = start.hitTiles();
        verify(tiles[0].best);
        keyClick(Qt.Key_Down);
        verify(tiles[0].activeFocus, "the arrows start at the best hit");
        keyClick(Qt.Key_Right);
        verify(tiles[1].activeFocus);
        keyClick(Qt.Key_Left);
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Kate"]);
    }

    function test_enter_starts_the_tile_in_focus_when_it_is_not_the_best_hit() {
        openWithApps();
        typeNow("k");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Right);
        verify(start.hitTiles()[1].activeFocus);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Konsole"]);
    }

    function test_an_app_started_more_often_stands_first_and_wide_among_equal_hits() {
        start.starts = { "org.example.KWrite": 2, "org.example.Konsole": 1 };
        openWithApps();
        typeNow("k");
        compare(hitNames(), ["KWrite", "Konsole", "Kate"]);
        verify(start.hitTiles()[0].best);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch KWrite"]);
    }

    function test_the_best_hit_changes_with_the_text_and_the_wide_tile_goes_to_the_new_first() {
        openWithApps();
        typeNow("k");
        compare(hitNames(), ["Kate", "Konsole", "KWrite"]);
        typeNow("o");
        compare(hitNames(), ["Konsole"]);
        const only = start.hitTiles();
        compare(only[0].columns, 2);
        verify(only[0].best);
    }

    function test_an_app_row_far_below_the_tiles_that_takes_the_focus_scrolls_into_view() {
        start.apps = Array.from({ length: 40 }, (_, i) => installedApp(`app ${i}`));
        openNow();
        typeNow("app");
        const results = named("results");
        compare(start.hitTiles().length, 5);
        for (let i = 0; i < 36; i++)
            keyClick(Qt.Key_Down);
        const last = start.searchRows()[34];
        verify(last.activeFocus);
        const top = last.mapToItem(results, 0, 0).y;
        verify(top >= 0 && top + last.height <= results.height, `whole in view at ${top}`);
    }

    function test_escape_in_a_search_closes_the_start_back_the_way_it_came_and_it_opens_again_without_the_search() {
        Prefs.motion = "on";
        openWithApps();
        typeNow("ko");
        keyClick(Qt.Key_Escape);
        verify(!start.wanted);
        verify(turner.running);
        verify(turner.back);
        tryVerify(() => closedSpy.count === 1, 3000);
        openNow();
        compare(start.query, "");
        verify(named("pivot").visible);
        verify(named("startPlace").visible);
        verify(!named("results").visible);
    }

    function test_escape_closes_the_start_from_a_hit_in_focus_too() {
        openWithApps();
        typeNow("k");
        keyClick(Qt.Key_Down);
        verify(start.hitTiles()[0].activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!start.wanted);
    }

    function test_escape_in_a_search_clears_it_and_stays_when_the_setting_says_back() {
        start.searchEscape = "back";
        openWithApps();
        typeNow("ko");
        keyClick(Qt.Key_Escape);
        compare(start.query, "");
        verify(start.wanted);
        keyClick(Qt.Key_Escape);
        verify(!start.wanted, "a second Escape closes it from the start place");
    }

    function test_back_clears_the_search_and_shows_the_place_before_and_a_second_back_closes() {
        openWithApps();
        typeNow("k");
        Prefs.motion = "off";
        keyClick(Qt.Key_Back);
        compare(start.query, "");
        verify(named("pivot").visible);
        verify(named("startPlace").visible);
        verify(!named("results").visible);
        verify(start.wanted);
        keyClick(Qt.Key_Back);
        verify(!start.wanted);
    }

    function test_back_alt_left_and_the_mouse_back_button_clear_the_search_first() {
        openWithApps();
        Prefs.motion = "off";
        for (const goBack of [() => keyClick(Qt.Key_Back), () => keyClick(Qt.Key_Left, Qt.AltModifier), () => mouseClick(start, start.width - 50, 50, Qt.BackButton)]) {
            keyClick("k");
            hitsFollowed();
            goBack();
            compare(start.query, "");
            verify(named("pivot").visible);
            verify(start.wanted);
        }
    }

    function test_erasing_to_nothing_clears_the_search() {
        openWithApps();
        typeNow("ko");
        Prefs.motion = "off";
        keyClick(Qt.Key_Backspace);
        keyClick(Qt.Key_Backspace);
        verify(named("pivot").visible);
        verify(named("startPlace").visible);
        verify(start.wanted);
    }

    // The search's line, edited as a field is, with the motion off so that each key's change stands at once.
    function openSearchFor(text: string): var {
        openWithApps();
        Prefs.motion = "off";
        for (const character of text)
            keyClick(character);
        hitsFollowed();
        return named("typed");
    }

    function keyClicks(key: int, times: int, modifiers: int) {
        for (let i = 0; i < times; i++)
            keyClick(key, modifiers);
    }

    function test_the_line_has_the_keys_once_the_search_shows_its_caret_after_what_was_typed_in_rekta_s_colours() {
        const line = openSearchFor("fi");
        verify(line.activeFocus);
        compare(line.cursorPosition, 2);
        verify(line.cursorVisible);
        compare(line.color, Tokens.color.textPrimary);
        compare(line.selectionColor, Tokens.color.accent);
        compare(line.selectedTextColor, Tokens.color.textOnAccent);
    }

    function test_ctrl_a_selects_the_whole_line_typing_replaces_it_and_backspace_or_delete_erase_it() {
        const line = openSearchFor("kate");
        keyClick(Qt.Key_A, Qt.ControlModifier);
        compare(line.selectedText, "kate");
        keyClick("w");
        compare(start.query, "w");
        keyClick(Qt.Key_A, Qt.ControlModifier);
        keyClick(Qt.Key_Backspace);
        compare(start.query, "");
        verify(named("pivot").visible, "the search ends");
        keyClick("k");
        keyClick(Qt.Key_A, Qt.ControlModifier);
        keyClick(Qt.Key_Delete);
        compare(start.query, "");
        verify(named("pivot").visible);
    }

    function test_ctrl_u_erases_to_the_line_s_start_and_ctrl_k_to_its_end() {
        const line = openSearchFor("kon sole");
        keyClicks(Qt.Key_Left, 4, Qt.NoModifier);
        keyClick(Qt.Key_U, Qt.ControlModifier);
        compare(start.query, "sole");
        compare(line.cursorPosition, 0);
        keyClick(Qt.Key_End);
        keyClicks(Qt.Key_Left, 2, Qt.NoModifier);
        keyClick(Qt.Key_K, Qt.ControlModifier);
        compare(start.query, "so");
        compare(line.cursorPosition, 2);
    }

    function test_ctrl_w_and_ctrl_backspace_erase_the_word_before_the_caret_and_ctrl_delete_the_word_after() {
        const line = openSearchFor("kate kon sole");
        keyClick(Qt.Key_W, Qt.ControlModifier);
        compare(start.query, "kate kon ");
        keyClick(Qt.Key_Backspace, Qt.ControlModifier);
        compare(start.query, "kate ");
        keyClick("w");
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Delete, Qt.ControlModifier);
        compare(start.query, "w");
        compare(line.cursorPosition, 0);
    }

    function test_arrows_ctrl_arrows_home_and_end_move_the_caret_and_with_shift_they_select() {
        const line = openSearchFor("kate kon");
        keyClick(Qt.Key_Home);
        compare(line.cursorPosition, 0);
        keyClick(Qt.Key_End);
        compare(line.cursorPosition, 8);
        keyClick(Qt.Key_Left);
        compare(line.cursorPosition, 7);
        keyClick(Qt.Key_Left, Qt.ControlModifier);
        compare(line.cursorPosition, 5);
        keyClick(Qt.Key_Right, Qt.ControlModifier);
        compare(line.cursorPosition, 8);
        keyClicks(Qt.Key_Left, 3, Qt.ShiftModifier);
        compare(line.selectedText, "kon");
        keyClick(Qt.Key_Left, Qt.ShiftModifier | Qt.ControlModifier);
        compare(line.selectedText, "kate kon");
        keyClick(Qt.Key_Right);
        compare(line.selectedText, "");
        compare(line.cursorPosition, 8);
        keyClick(Qt.Key_Home, Qt.ShiftModifier);
        compare(line.selectedText, "kate kon");
        keyClick(Qt.Key_Left);
        keyClick(Qt.Key_End, Qt.ShiftModifier);
        compare(line.selectedText, "kate kon");
        verify(line.activeFocus, "the arrows stay in the line");
    }

    function test_ctrl_c_ctrl_x_and_ctrl_v_copy_cut_and_paste_and_a_paste_keeps_its_first_line() {
        const line = openSearchFor("kon sole");
        keyClick(Qt.Key_Left, Qt.ShiftModifier | Qt.ControlModifier);
        keyClick(Qt.Key_C, Qt.ControlModifier);
        compare(start.query, "kon sole");
        keyClick(Qt.Key_X, Qt.ControlModifier);
        compare(start.query, "kon ");
        keyClick(Qt.Key_V, Qt.ControlModifier);
        keyClick(Qt.Key_V, Qt.ControlModifier);
        compare(start.query, "kon solesole");
        const lines = createTemporaryQmlObject("import QtQuick; TextEdit { text: 'kate\\nkonsole\\n' }", testCase);
        lines.selectAll();
        lines.copy();
        line.forceActiveFocus();
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_V, Qt.ControlModifier);
        compare(start.query, "katekon solesole");
        compare(line.cursorPosition, 4);
    }

    function test_ctrl_z_takes_back_the_last_change() {
        openSearchFor("kate kon");
        keyClick(Qt.Key_W, Qt.ControlModifier);
        compare(start.query, "kate ");
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(start.query, "kate kon");
        keyClick(Qt.Key_End);
        keyClicks(Qt.Key_Left, 2, Qt.NoModifier);
        keyClick(Qt.Key_K, Qt.ControlModifier);
        compare(start.query, "kate k");
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(start.query, "kate kon");
    }

    function test_a_double_click_on_the_line_selects_a_word() {
        const line = openSearchFor("kate kon");
        const kon = line.positionToRectangle(6);
        mouseDoubleClickSequence(line, kon.x, kon.y + kon.height / 2);
        compare(line.selectedText, "kon");
    }

    function test_down_or_tab_go_on_to_the_hits_and_up_or_shift_tab_back_to_the_line() {
        const line = openSearchFor("k");
        const first = start.hitTiles()[0];
        keyClick(Qt.Key_Tab);
        verify(first.activeFocus);
        keyClick(Qt.Key_Backtab);
        verify(line.activeFocus);
        keyClick(Qt.Key_Down);
        verify(first.activeFocus);
        keyClick(Qt.Key_Up);
        verify(line.activeFocus);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Kate"], "enter in the line presses the first hit");
    }

    function test_a_row_of_the_search_sinks_under_the_pointer_and_its_whole_way_under_a_finger_s_tap() {
        openSearchFor("ons");
        // The rows stand where they belong only once the column has laid out.
        waitForPolish(testCase.Window.window);
        const row = start.searchRows()[0];
        const face = findChild(row, "face");
        mousePress(row);
        compare(face.scale, Tokens.rowPressScale);
        mouseMove(row, row.width / 2 + 4, row.height + 200);
        mouseRelease(row, row.width / 2 + 4, row.height + 200);
        compare(face.scale, 1);
        compare(calls, [], "let go elsewhere it does nothing");
        mousePress(row);
        verify(row.answer.held);
        row.children.find(child => child instanceof MouseArea).canceled();
        verify(!row.answer.held, "a scroll that takes the press over lets it go");
        mouseMove(row, row.width / 2 + 4, row.height + 200);
        mouseRelease(row, row.width / 2 + 4, row.height + 200);
        Prefs.motion = "on";
        let deepest = 1;
        face.scaleChanged.connect(() => (deepest = Math.min(deepest, face.scale)));
        const touch = touchEvent(row);
        touch.press(0, row).commit();
        touch.release(0, row).commit();
        compare(calls.length, 1, "it acts on the release");
        tryVerify(() => deepest === Tokens.rowPressScale, 5000, "and still shows the whole sink");
    }

    function test_typing_or_erasing_with_a_hit_in_focus_goes_on_in_the_line_at_its_caret() {
        const line = openSearchFor("ons");
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Down);
        verify(start.searchRows()[0].activeFocus, "the row of a name holding the text");
        keyClick("k");
        compare(start.query, "kons");
        verify(line.activeFocus);
        compare(line.cursorPosition, 1);
        keyClick(Qt.Key_Down);
        verify(start.hitTiles()[0].activeFocus);
        keyClick(Qt.Key_Backspace);
        compare(start.query, "ons");
        verify(line.activeFocus);
        compare(line.cursorPosition, 0);
    }

    function test_while_the_start_turns_out_the_line_takes_no_edit() {
        const line = openSearchFor("kate");
        Prefs.motion = "system";
        keyClick(Qt.Key_Escape);
        verify(turner.running);
        keyClick("x");
        keyClick(Qt.Key_U, Qt.ControlModifier);
        compare(start.query, "kate");
        verify(line.readOnly);
    }

    function test_a_letter_typed_right_after_opening_shows_the_title_and_the_hits_before_the_opening_could_have_landed() {
        Prefs.motion = "on";
        start.apps = searchableApps();
        start.open();
        keyClick("k");
        verify(!start.turning, "the opening stands at its end");
        compare(start.phase, "open");
        verify(start.holdsKeyboard, "the windows stay back");
        tryVerify(() => named("results").visible, 600);
        compare(named("typed").text, "k");
        compare(hitNames(), ["Kate", "Konsole", "KWrite"]);
    }

    function test_a_letter_typed_while_the_parts_turn_in_ends_the_turn_in_its_end_state_and_the_search_follows() {
        Prefs.motion = "on";
        start.apps = searchableApps();
        start.open();
        tryVerify(() => turner.running, 2000);
        turner.paused = true;
        turner.elapsed = 1;
        const tiles = tilesIn("pinned");
        const parts = [named("pivot"), ...tiles];
        const motions = noteMotions();
        keyClick("k");
        turner.paused = false;
        verify(!turner.running);
        compare(start.phase, "open");
        verify(parts.every(part => Array.from(part.transform).every(transform => (transform as Translate) === null)), "risen all the way");
        compare(named("typed").text, "k");
        compare(shownOpacity(named("typed")), 1, "the title stands at once");
        hitsFollowed();
        compare(notedMotionsOf(motions, tiles).length, tiles.length, "and the tiles leave from there");
        tryVerify(() => named("results").visible, 1000, "the paused turn would never have landed");
        compare(hitNames(), ["Kate", "Konsole", "KWrite"]);
    }

    function test_arrows_and_enter_act_on_the_hits_right_after_a_letter_typed_while_the_start_opens() {
        Prefs.motion = "on";
        start.apps = searchableApps();
        start.open();
        keyClick("k");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Right);
        verify(start.hitTiles()[1].activeFocus);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Konsole"]);
        tryVerify(() => closedSpy.count === 1, 3000);
        start.open();
        tryVerify(() => turner.running, 2000);
        keyClick("k");
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Konsole", "launch Kate"], "enter presses the first hit");
    }

    // The opacity an item shows with: its own times that of every item around it, none if one is hidden.
    function shownOpacity(item: Item): real {
        let opacity = 1;
        for (let at = item; at; at = at.parent)
            opacity *= at.visible ? at.opacity : 0;
        return opacity;
    }

    function test_a_letter_stands_in_the_title_at_once_and_from_the_next_frame_the_place_s_parts_leave_then_the_hits_arrive() {
        Prefs.motion = "on";
        openWithApps();
        const presence = named("presence");
        const pinned = tilesIn("pinned");
        holdHits();
        keyClick("k");
        compare(named("typed").text, "k");
        compare(shownOpacity(named("typed")), 1, "whole, with no motion of its own");
        compare(shownOpacity(named("suche")), 1);
        verify(named("typed").activeFocus);
        verify(!named("pivot").visible, "the title stands where the pivot stood");
        verify(named("hitsFollow").running, "nothing for the hits holds up the frame that shows the letter");
        verify(!presence.running);
        compare(start.hitTiles().length, 0);
        const motions = noteMotions();
        letHitsFollow();
        const leaving = notedMotionsOf(motions, pinned);
        compare(leaving.length, pinned.length);
        verify(leaving.every(motion => motion.shown), "the place leaves in view");
        verify(leaving.every(motion => motion.duration === Tokens.durationQuick && motion.to.opacity === 0));
        tryVerify(() => named("results").visible, 1000);
        const tiles = start.hitTiles();
        compare(notedMotionsOf(motions, tiles).length, tiles.length);
        verify(notedMotionsOf(motions, tiles).every(motion => motion.from.scale === Geometry.arriveTileScale && motion.duration === Tokens.durationLong));
        tryVerify(() => !presence.running, 1000);
        compare(notedMotionsOf(motions, [named("typed"), named("suche"), named("searchTitle")]).length, 0, "the title stays as it stands");
        verify(tiles.every(tile => tile.opacity === 1));
    }

    function test_a_window_whose_tile_still_fades_in_when_the_hits_follow_leaves_with_the_place_and_only_parts_of_the_place_move() {
        Prefs.motion = "on";
        openWithApps();
        const presence = named("presence");
        holdHits();
        keyClick("k");
        const before = tilesIn("running");
        start.windows = [...start.windows, fakeWindow("dolphin", 40)];
        tryVerify(() => tilesIn("running").some(tile => !before.includes(tile) && tile.opacity > 0 && tile.opacity < 1), 1000, "the new window's tile fades in");
        letHitsFollow();
        verify(presence.moving.length > 0, "the place leaves");
        verify(presence.moving.every(motion => motion.item !== null), "and nothing but its parts moves");
        tryVerify(() => named("results").visible, 1000);
        tryVerify(() => !presence.running, 1000);
        verify(start.hitTiles().every(tile => tile.opacity === 1));
    }

    function test_a_later_letter_stands_in_the_title_at_once_and_its_hits_follow_from_the_next_frame_too() {
        openWithApps();
        typeNow("k");
        const before = hitNames();
        holdHits();
        keyClick("o");
        compare(named("typed").text, "ko");
        verify(named("hitsFollow").running, "nothing for the hits holds up the frame that shows the letter");
        compare(hitNames(), before, "the hits of what was typed before stand until the frame is taken");
        letHitsFollow();
        compare(hitNames(), ["Konsole"]);
    }

    // A render loop on the GUI thread says it has taken the frame before it draws it; the hits change nothing in between.
    function test_the_hits_change_nothing_between_taking_the_frame_with_the_letter_and_drawing_it() {
        openWithApps();
        const window = start.Window.window;
        const taken = [];
        const noteTaken = () => taken.push({
                waitsFor: named("hitsFollow").waitsFor,
                results: named("results").visible
            });
        window.afterSynchronizing.connect(noteTaken);
        keyClick("k");
        hitsFollowed();
        window.afterSynchronizing.disconnect(noteTaken);
        verify(named("results").visible);
        compare(taken.find(frame => frame.waitsFor !== "frame"), {
            waitsFor: "turn",
            results: false
        });
    }

    function test_enter_right_after_a_letter_presses_the_best_hit_its_hits_not_yet_followed() {
        openWithApps();
        holdHits();
        keyClick("k");
        verify(named("hitsFollow").running);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Kate"]);
    }

    function test_a_letter_erased_before_its_hits_followed_brings_the_pivot_back_at_once_and_the_place_never_moved() {
        Prefs.motion = "on";
        openWithApps();
        holdHits();
        keyClick("k");
        verify(named("hitsFollow").running);
        keyClick(Qt.Key_Backspace);
        compare(start.query, "");
        verify(named("pivot").visible);
        verify(!named("searchTitle").visible);
        verify(!named("hitsFollow").running);
        verify(!named("presence").running, "nothing leaves or comes");
        verify(searchField().inputFocus, "the line hands the keys to the field");
    }

    function test_typing_on_the_hits_that_no_longer_match_leave_and_the_rest_close_up() {
        Prefs.motion = "on";
        openWithApps();
        typeNow("k");
        const [kate, konsole, kwrite] = start.hitTiles();
        const motions = noteMotions();
        keyClick("w");
        hitsFollowed();
        compare(notedMotionsOf(motions, [kate, konsole]).length, 2);
        verify(notedMotionsOf(motions, [kate, konsole]).every(motion => motion.to.scale === Geometry.leaveTileScale));
        tryVerify(() => notedMotionsOf(motions, [kwrite]).length === 1, 1000);
        const glide = notedMotionsOf(motions, [kwrite])[0];
        compare(glide.from.x, 3 * (Tokens.tileUnit + Tokens.spaceS));
        compare(glide.duration, Tokens.durationModerate);
        compare(glide.curve, Tokens.easeBase);
        tryVerify(() => !named("presence").running, 1000);
        compare(start.hitTiles(), [kwrite], "the same tile");
        compare(kwrite.x, 0);
    }

    function test_erasing_brings_back_the_hits_that_match_again_rising_into_their_place() {
        Prefs.motion = "on";
        openWithApps();
        typeNow("kw");
        keyClick(Qt.Key_Backspace);
        tryVerify(() => start.hitTiles().length === 3, 1000);
        const [kate, konsole] = start.hitTiles();
        const arriving = motionsOf([kate, konsole]);
        compare(arriving.length, 2);
        for (const motion of arriving) {
            compare(motion.from.y, Geometry.arriveShift);
            compare(motion.from.opacity, 0);
            compare(motion.curve, Tokens.easeLanding);
        }
    }

    // A fading item draws through a layer whose source Qt puts beside it, among the parts of the view.
    function test_clearing_while_hits_still_fade_in_takes_only_the_hits_and_title_as_parts() {
        Prefs.motion = "on";
        openWithApps();
        typeNow("kx");
        keyClick(Qt.Key_Backspace);
        tryVerify(() => start.hitTiles().some(tile => tile.opacity > 0 && tile.opacity < 1), 1000);
        keyClick(Qt.Key_Backspace);
        verify(named("presence").moving.every(motion => motion.item !== null));
        tryVerify(() => named("startPlace").visible && !named("presence").running, 2000);
    }

    function test_more_than_sixty_changes_apply_at_once() {
        Prefs.motion = "on";
        start.apps = Array.from({ length: 61 }, (_, i) => installedApp(`app ${i}`));
        openNow();
        keyClick("a");
        hitsFollowed();
        verify(!named("presence").running);
        verify(named("results").visible);
        compare(start.hitTiles().length, 5);
        compare(rowTexts("apps").length, 56);
    }

    // Each row reading them from all the others would read the whole group again whenever a row comes or goes.
    function test_a_search_group_reads_once_for_all_its_rows_what_lines_up_their_texts() {
        start.apps = Array.from({ length: 61 }, (_, i) => installedApp(`app ${i}`));
        openNow();
        keyClick("a");
        hitsFollowed();
        const rows = start.searchRows().filter(row => row.parent.objectName === "apps");
        compare(rows.length, 56);
        const group = rows[0].parent;
        verify(rows.every(row => row.column === group));
        compare([group.menuHasIcons, group.menuHasCheckWithIcon], [rows.some(row => row.hasIcon), false]);
    }

    function test_under_reduced_motion_the_search_comes_and_goes_at_once() {
        openWithApps();
        Prefs.motion = "off";
        keyClick("k");
        hitsFollowed();
        verify(named("results").visible);
        verify(!named("presence").running);
        verify(start.hitTiles().every(tile => tile.opacity === 1));
        keyClick(Qt.Key_Back);
        verify(named("startPlace").visible);
        verify(tilesIn("pinned").every(tile => tile.opacity === 1));
    }

    function test_a_search_stays_where_it_is_under_a_sideways_wheel() {
        openWithApps();
        typeNow("k");
        mouseWheel(named("results"), 100, 100, -120, 0);
        compare(named("pivot").currentIndex, 0);
        verify(named("results").visible);
    }

    function test_the_start_opens_again_without_the_search() {
        openWithApps();
        typeNow("k");
        Prefs.motion = "off";
        start.toggle();
        start.toggle();
        compare(start.query, "");
        verify(named("pivot").visible);
        verify(named("startPlace").visible);
        compare(start.hitTiles().length, 0);
    }

    function wordOf(strip: string, index: int): var {
        return findChild(findChild(named(strip), `title-${index}`), "word");
    }

    function test_on_the_glass_inactive_titles_take_text_contrast_high_and_active_ones_and_those_under_the_pointer_text_primary() {
        openWithApps();
        mouseMove(testCase, testCase.width - 1, testCase.height - 1);
        for (const strip of ["pivot", "sectionStrip", "appsStrip"]) {
            compare(wordOf(strip, 0).color, Tokens.color.textPrimary, `${strip}: the active title`);
            compare(wordOf(strip, 1).color, Tokens.color.textContrastHigh, `${strip}: an inactive title`);
        }
        mouseMove(findChild(named("pivot"), "title-1"));
        tryCompare(wordOf("pivot", 1), "color", Tokens.color.textPrimary, Tokens.durationShort * 3);
    }

    // [name, item] of the titles on the glass: each strip's active and an inactive title, what was typed and "suche".
    function titlesOnTheGlass(): var {
        const titles = [["typed", named("typed")], ["suche", named("suche")]];
        for (const strip of ["pivot", "sectionStrip", "appsStrip"])
            titles.push([`${strip} active`, wordOf(strip, 0)], [`${strip} inactive`, wordOf(strip, 1)]);
        return titles;
    }

    // Whatever the windows show lies under the glass, its blur averaging it, so white and black are the limits; Rekta
    // asks 4.5:1 there, 7:1 under more contrast, large type too (colour.md:85–98). Measured at each title's own colour.
    function test_every_title_on_the_glass_keeps_4_5_to_1_over_white_and_black_and_7_to_1_under_more_contrast() {
        const luminance = colour => {
            const channel = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
            return 0.2126 * channel(colour.r) + 0.7152 * channel(colour.g) + 0.0722 * channel(colour.b);
        };
        const over = (top, below) => Qt.rgba(top.r * top.a + below.r * (1 - top.a), top.g * top.a + below.g * (1 - top.a), top.b * top.a + below.b * (1 - top.a), 1);
        const ratio = (a, b) => (Math.max(luminance(a), luminance(b)) + 0.05) / (Math.min(luminance(a), luminance(b)) + 0.05);
        mouseMove(testCase, testCase.width - 1, testCase.height - 1);
        for (const [theme, moreContrast] of [["light", false], ["dark", false], ["light", true], ["dark", true]]) {
            Prefs.theme = theme;
            Tokens.moreContrast = moreContrast;
            // A Start made in the scheme: its colours stand at once, with no change to ease.
            start = createTemporaryObject(startComponent, testCase);
            openWithApps();
            const glass = named("glass").color;
            for (const [title, item] of titlesOnTheGlass()) {
                const measured = Math.min(ratio(item.color, over(glass, Qt.rgba(1, 1, 1, 1))), ratio(item.color, over(glass, Qt.rgba(0, 0, 0, 1))));
                verify(measured >= (moreContrast ? 7 : 4.5), `${theme}${moreContrast ? " under more contrast" : ""}: ${title} at ${measured.toFixed(2)}:1 on glass over white or black`);
            }
        }
    }

    // Launch tiles 1 × 1, 2 × 1 and 2 × 2, with and without a count, and preview tiles cut from a tall and a wide window.
    function sheetStart(backdrop: Item): var {
        return createTemporaryObject(startComponent, backdrop, {
            width: backdrop.width,
            height: backdrop.height,
            windows: [Object.assign(fakeWindow("konsole: build", 10), {
                    pictureSize: Qt.size(900, 1600),
                    icon: largeIcon
                }), Object.assign(fakeWindow("Rekta Design — docs", 30), {
                    pictureSize: Qt.size(1600, 900)
                })],
            pinned: [Object.assign(fakeApp("Systemeinstellungen", 1), {
                    icon: largeIcon
                }), Object.assign(fakeApp("Dolphin", 2), {
                    icon: largeIcon
                }), fakeApp("Konsole", 1), Object.assign(fakeApp("Kate", 2), {
                    rows: 2,
                    icon: largeIcon
                }), Object.assign(fakeApp("Elisa", 1), {
                    icon: largeIcon
                })],
            unseen: {
                "org.example.Systemeinstellungen": 3,
                "org.example.Kate": 12,
                "org.example.Elisa": 128
            },
            preview: previewComponent
        });
    }

    function test_a_press_anywhere_in_the_start_takes_the_ring_and_an_arrow_brings_it_back() {
        openWithApps();
        const rings = item => (item instanceof FocusRing && item.visible ? 1 : 0) + Array.from(item.children).reduce((sum, child) => sum + rings(child), 0);
        keyClick(Qt.Key_Tab);
        compare(rings(start), 1);
        mouseClick(start, 2, start.height - 2);
        compare(rings(start), 0);
        keyClick(Qt.Key_Tab);
        compare(rings(start), 1);
    }

    function test_contact_sheet() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ContactSheets.colourSets) {
            for (const density of ["compact", "comfortable"]) {
                useColours(theme);
                Prefs.density = density;
                const backdrop = createTemporaryObject(backdropComponent, testCase);
                const sheet = sheetStart(backdrop);
                // No pointer left over a tile: the focus ring shows the keyboard, not a hover tint.
                mouseMove(backdrop, backdrop.width - 1, backdrop.height - 1);
                Prefs.motion = "off";
                sheet.open();
                Prefs.motion = "system";
                keyClick(Qt.Key_Down);
                wait(Tokens.durationShort);
                grabImage(backdrop).save(`start-sheet-${theme}-${density}.png`);
                verify(sheet.wanted, `${theme} ${density}`);
            }
        }
    }

    // The Start rising at the moments after its hand-over, the pivot ahead and the rest in waves behind it.
    function test_contact_sheet_of_the_start_rising() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            useColours(theme);
            const backdrop = createTemporaryObject(backdropComponent, testCase);
            const sheet = sheetStart(backdrop);
            mouseMove(backdrop, backdrop.width - 1, backdrop.height - 1);
            Prefs.motion = "on";
            sheet.open();
            const rising = findChild(sheet, "turn");
            tryVerify(() => rising.running, 2000);
            rising.paused = true;
            for (const time of [0, 60, 120, 240, 400, 825]) {
                rising.elapsed = time;
                waitForRendering(backdrop);
                grabImage(backdrop).save(`start-rise-${theme}-${time}.png`);
            }
            verify(!rising.running, `${theme}: every part let go as it landed`);
        }
    }

    function test_contact_sheet_of_the_compact_start_at_720_by_1280() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            // The window takes the surface's size, as the grab shows only what the window holds.
            testCase.width = 720;
            testCase.height = 1280;
            const backdrop = createTemporaryObject(backdropComponent, testCase);
            const sheet = sheetStart(backdrop);
            mouseMove(backdrop, backdrop.width - 1, backdrop.height - 1);
            Prefs.motion = "off";
            sheet.open();
            Prefs.motion = "system";
            wait(Tokens.durationShort);
            grabImage(backdrop).save(`start-sheet-${theme}-720x1280.png`);
            verify(!findChild(sheet, "panorama").sideways, theme);
        }
        testCase.width = 1600;
        testCase.height = 900;
    }

    function test_contact_sheet_of_the_search() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const backdrop = createTemporaryObject(backdropComponent, testCase);
            const sheet = createTemporaryObject(startComponent, backdrop);
            sheet.apps = searchableApps();
            Prefs.motion = "off";
            sheet.open();
            keyClick("f");
            keyClick("i");
            keyClick(Qt.Key_Down);
            hitsFollowedIn(sheet);
            Prefs.motion = "system";
            saveSearchImage(sheet, backdrop, `start-search-sheet-${theme}.png`);
            compare(sheet.query, "fi", theme);
        }
    }


    function test_contact_sheet_of_the_search_with_the_best_hit() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const backdrop = createTemporaryObject(backdropComponent, testCase);
            const sheet = createTemporaryObject(startComponent, backdrop);
            sheet.apps = searchableApps().map(app => app.name === "Konsole" ? Object.assign(app, {
                    icon: largeIcon
                }) : app);
            sheet.unseen = {
                "org.example.Kate": 2,
                "org.example.KWrite": 14
            };
            Prefs.motion = "off";
            sheet.open();
            keyClick("k");
            keyClick(Qt.Key_Down);
            hitsFollowedIn(sheet);
            Prefs.motion = "system";
            saveSearchImage(sheet, backdrop, `start-search-best-${theme}.png`);
            compare(sheet.query, "k", theme);
        }
    }

    // The search for "k", seven hits and a window's row: compact at 720 × 1280 between the sections' edges, its grid
    // stretched; sideways at 1080 × 1920 five whole units, as many as fit there.
    function test_contact_sheets_of_the_search_compact_and_sideways_at_1080_by_1920() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        const sizes = [["compact", Qt.size(720, 1280)], ["1080x1920", Qt.size(1080, 1920)]];
        for (const theme of ["light", "dark"]) {
            for (const [name, size] of sizes) {
                Prefs.theme = theme;
                // The window takes the surface's size, as the grab shows only what the window holds.
                testCase.width = size.width;
                testCase.height = size.height;
                const backdrop = createTemporaryObject(backdropComponent, testCase);
                const sheet = createTemporaryObject(startComponent, backdrop, {
                    apps: manyKApps(),
                    unseen: {
                        "org.example.KWrite": 4
                    }
                });
                mouseMove(backdrop, backdrop.width - 1, backdrop.height - 1);
                Prefs.motion = "off";
                sheet.open();
                keyClick("k");
                hitsFollowedIn(sheet);
                Prefs.motion = "system";
                saveSearchImage(sheet, backdrop, `start-search-${name}-${theme}.png`);
                compare(findChild(sheet, "hits").across, name === "compact" ? 3 : 5, `${theme} ${name}`);
            }
        }
    }
    // The caret inside "fire|fox", then "fire" selected. Each is taken right after a key, which lights the caret.
    function test_contact_sheet_of_the_search_line() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const backdrop = createTemporaryObject(backdropComponent, testCase);
            const sheet = createTemporaryObject(startComponent, backdrop);
            sheet.apps = searchableApps();
            Prefs.motion = "off";
            sheet.open();
            for (const character of "firefox")
                keyClick(character);
            keyClicks(Qt.Key_Left, 3, Qt.NoModifier);
            hitsFollowedIn(sheet);
            waitForRendering(backdrop);
            verify(findChild(sheet, "typed").cursorVisible);
            grabImage(backdrop).save(`start-search-caret-${theme}.png`);
            keyClick(Qt.Key_Home, Qt.ShiftModifier);
            saveSearchImage(sheet, backdrop, `start-search-selection-${theme}.png`);
            Prefs.motion = "system";
            compare(findChild(sheet, "typed").selectedText, "fire", theme);
        }
    }

    // Moments of the turn, each a third of the size: opening (the glass alone, a quarter, half, landed), then closing
    // after a press (as the pressed tile starts, the last to start, and halfway through its turn). The glass alone is taken
    // last, as its parts start on the clock.
    function test_a_start_taken_down_in_the_middle_of_its_turn_lays_no_panorama_out_any_more() {
        Prefs.motion = "on";
        const sheet = createTemporaryObject(framesComponent, testCase);
        openingFrame(sheet, 1, 0.25).paused = false;
        sheet.destroy();
        wait(Tokens.durationModerate);
    }

    function test_contact_sheet_of_the_turn() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        Prefs.motion = "on";
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const sheet = createTemporaryObject(framesComponent, testCase);
            const turners = [
                openingFrame(sheet, 1, 0.25),
                openingFrame(sheet, 2, 0.5),
                openingFrame(sheet, 3, 1),
                closingFrame(sheet, 4, 0),
                closingFrame(sheet, 5, 0.5),
                openingFrame(sheet, 0, 0.1)
            ];
            waitForRendering(sheet);
            grabImage(sheet).save(`start-turn-sheet-${theme}.png`);
            turners.forEach(turner => turner.paused = false);
            verify(turners.every(turner => turner !== null), theme);
        }
    }

    function placeOf(sheet: var, index: int): var {
        return findChild(findChild(sheet, `frame${index}`), "place");
    }

    function lengthOf(turns: var): real {
        return Math.max(...turns.map(turn => turn.at + turn.duration));
    }

    // Opens a frame's Start and holds its turn at a share of its length.
    function openingFrame(sheet: var, index: int, share: real): var {
        const place = placeOf(sheet, index);
        const turner = findChild(place, "turn");
        place.open();
        tryVerify(() => turner.running, 2000);
        turner.paused = true;
        turner.elapsed = share * lengthOf(turner.arrivingTurns);
        return turner;
    }

    // Presses a frame's dolphin tile and holds the turn out at a share of that tile's own turn.
    function closingFrame(sheet: var, index: int, share: real): var {
        const place = placeOf(sheet, index);
        const turner = findChild(place, "turn");
        Prefs.motion = "off";
        place.open();
        Prefs.motion = "system";
        const dolphin = findChild(findChild(place, "pinned"), "grid").children[1];
        place.press(dolphin, () => {});
        turner.paused = true;
        const turn = turner.leavingTurns.find(leaving => leaving.part.item === dolphin);
        turner.elapsed = turn.at + share * turn.duration;
        return turner;
    }

    Component {
        id: framesComponent

        Grid {
            columns: 3

            Repeater {
                model: 6

                delegate: Item {
                    required property int index

                    objectName: `frame${index}`
                    width: testCase.width / 3
                    height: testCase.height / 3
                    clip: true

                    Rectangle {
                        width: testCase.width
                        height: testCase.height
                        scale: 1 / 3
                        transformOrigin: Item.TopLeft
                        color: "white"

                        Rectangle {
                            x: parent.width / 2
                            width: parent.width / 2
                            height: parent.height
                            color: "black"
                        }

                        StartPlace {
                            objectName: "place"
                            anchors.fill: parent
                            windows: [testCase.fakeWindow("konsole: build", 10), testCase.fakeWindow("Rekta Design — docs", 30)]
                            pinned: [testCase.fakeApp("systemsettings", 1), testCase.fakeApp("dolphin", 2), testCase.fakeApp("konsole", 1)]
                            preview: previewComponent
                        }
                    }
                }
            }
        }
    }

    // A light and a dark window behind the glass, as the Start shows over them.
    Component {
        id: backdropComponent

        Rectangle {
            width: testCase.width
            height: testCase.height
            color: "white"

            Rectangle {
                x: parent.width / 2
                width: parent.width / 2
                height: parent.height
                color: "black"
            }
        }
    }

    // Pages of System Settings, as the app model shapes them.
    function settingsPages(): var {
        return [
            Object.assign(installedApp("Bluetooth"), { id: "kcm_bluetooth" }),
            Object.assign(installedApp("Datum und Zeit"), { id: "kcm_clock" }),
            Object.assign(installedApp("Tastatur"), { id: "kcm_keyboard" })
        ];
    }

    function fakeCommands(): var {
        const say = (text, keywords) => ({
                text: text,
                keywords: keywords,
                run: () => testCase.calls = [...testCase.calls, `command ${text}`]
            });
        return [
            Object.assign(say("sperren", ["lock"]), { key: "Meta L" }),
            say("dunkel an", ["dark"]),
            say("dateien schließen", []),
            say("zeit anzeigen", []),
            {
                word: "ton",
                at: percent => say(`ton auf ${percent} %`, [])
            }
        ];
    }

    // The Start open with every kind of thing to find.
    function openWithEverything() {
        start.windows = [fakeWindow("konsole: build", 10), fakeWindow("Dateien — home", 30)];
        start.settings = settingsPages();
        start.commands = fakeCommands();
        openWithApps();
    }

    function rowTexts(group: string): var {
        return start.searchRows().filter(row => row.parent.objectName === group).map(row => row.text);
    }

    function groupNames(): var {
        return start.rowGroups.map(group => group.name);
    }

    function test_every_kind_is_found_by_the_first_letters_of_a_word() {
        openWithEverything();
        typeNow("sp");
        compare(rowTexts("befehle"), ["sperren"]);
        start.query = "";
        typeNow("dun");
        compare(rowTexts("befehle"), ["dunkel an"]);
        start.query = "";
        typeNow("blue");
        compare(rowTexts("einstellungen"), ["Bluetooth"]);
        start.query = "";
        typeNow("build");
        compare(rowTexts("fenster"), ["konsole: build"]);
    }

    function test_apps_stand_as_tiles_and_the_other_kinds_as_rows_below_under_their_headings_in_order() {
        openWithEverything();
        typeNow("da");
        compare(hitNames(), ["Dateien"]);
        compare(groupNames(), ["fenster", "einstellungen", "befehle"]);
        compare(rowTexts("fenster"), ["Dateien — home"]);
        compare(rowTexts("einstellungen"), ["Datum und Zeit"]);
        compare(rowTexts("befehle"), ["dateien schließen", "dunkel an"]);
        const tile = start.hitTiles()[0];
        let above = tile.mapToItem(named("results").contentItem, 0, tile.height).y;
        for (const name of groupNames()) {
            const heading = findChild(findChild(named("rows"), name), "heading");
            verify(heading.visible);
            compare(heading.text, name);
            const top = heading.mapToItem(named("results").contentItem, 0, 0).y;
            verify(top > above, `${name} below the one before`);
            above = top;
        }
    }

    function test_a_group_without_a_hit_has_no_heading() {
        openWithEverything();
        typeNow("blue");
        compare(groupNames(), ["einstellungen"]);
        verify(!findChild(named("rows"), "fenster").visible);
        verify(!findChild(named("rows"), "befehle").visible);
        compare(hitNames(), []);
    }

    // A hundred and twenty apps and as many settings pages: one letter finds far more rows than are in view.
    function openWithManyApps() {
        start.settings = ManyApps.names.map(name => Object.assign(installedApp(`${name} Einstellungen`), {
                id: `kcm_${name}`
            }));
        start.apps = ManyApps.names.map(name => installedApp(name));
        openNow();
    }

    function shownHits(): var {
        return {
            tiles: hitNames(),
            rows: start.searchRows().map(row => `${row.parent.objectName}: ${row.text}${row.best ? " (best)" : ""}`)
        };
    }

    function rowsFound(): var {
        const rows = [];
        for (const group of start.rowGroups)
            rows.push(...group.rows.map(row => `${group.name}: ${row.text}${row.best ? " (best)" : ""}`));
        return rows;
    }

    function rowsMade(): int {
        return named("rows").children.reduce((count, group) => count + (group.children ?? []).filter(row => (row as SearchRow) !== null).length, 0);
    }

    function test_many_hits_show_the_same_tiles_and_rows_typed_afresh_typed_on_or_erased_back() {
        openWithManyApps();
        const afresh = {};
        for (const text of ["e", "en", "ent"]) {
            start.query = "";
            typeNow(text);
            afresh[text] = shownHits();
            compare(afresh[text].rows, rowsFound(), `every row of "${text}" in its order`);
        }
        start.query = "";
        typeNow("e");
        compare(shownHits(), afresh.e);
        verify(afresh.e.rows.length > start.rowsInView, "more rows than are in view");
        typeNow("n");
        compare(shownHits(), afresh.en);
        typeNow("t");
        compare(shownHits(), afresh.ent);
        keyClick(Qt.Key_Backspace);
        hitsFollowed();
        compare(shownHits(), afresh.en);
        keyClick(Qt.Key_Backspace);
        hitsFollowed();
        compare(shownHits(), afresh.e);
    }

    function test_typing_on_and_erasing_give_the_rows_other_words_and_make_none_anew() {
        openWithManyApps();
        typeNow("e");
        const rows = start.searchRows();
        const made = rowsMade();
        typeNow("n");
        keyClick(Qt.Key_Backspace);
        hitsFollowed();
        const again = start.searchRows();
        compare(again.length, rows.length);
        verify(again.every((row, k) => row === rows[k]), "the same rows");
        compare(rowsMade(), made, "none made anew");
        start.query = "";
        typeNow("en");
        verify(start.searchRows().every(row => rows.includes(row)), "a later search takes the rows made before");
    }

    function test_the_tiles_and_rows_of_many_hits_are_made_over_several_turns_hidden_so_no_key_waits_for_them() {
        openWithManyApps();
        typeNow("ent");
        start.makingTime = 0;
        const before = start.hitTiles().length;
        const follow = named("hitsFollow");
        const seen = [];
        follow.waitsForChanged.connect(() => seen.push({
                waitsFor: follow.waitsFor,
                made: rowsMade(),
                tilesShown: named("hits").children.filter(item => (item as Tile)?.visible === true).length
            }));
        keyClick(Qt.Key_Backspace);
        keyClick(Qt.Key_Backspace);
        tryVerify(() => !follow.running, 10000);
        const needed = rowsFound().length;
        const making = seen.filter(state => state.waitsFor === "rows");
        verify(making.some(state => state.made < needed), JSON.stringify(seen));
        verify(making.every(state => state.tilesShown === before), "the tiles made ahead wait hidden");
        compare(rowsMade(), needed);
        compare(start.hitTiles().length, 5);
    }

    function test_a_start_closed_while_the_rows_of_many_hits_are_made_shows_none_of_its_hits_as_it_turns_out() {
        Prefs.motion = "on";
        openWithManyApps();
        const follow = named("hitsFollow");
        let closedAmid = false;
        let madeAtEscape = 0;
        follow.waitsForChanged.connect(() => {
            if (follow.waitsFor !== "rows" || closedAmid)
                return;
            closedAmid = true;
            keyClick(Qt.Key_Escape);
            madeAtEscape = rowsMade();
        });
        const results = named("results");
        const shown = [];
        results.visibleChanged.connect(() => shown.push({
                visible: results.visible,
                phase: start.phase
            }));
        keyClick("e");
        tryVerify(() => closedSpy.count === 1, 3000);
        verify(closedAmid, "Escape came while the rows were made");
        compare(shown.filter(change => change.visible), [], JSON.stringify(shown));
        compare(follow.waitsFor, "", "nothing left to make");
        compare(rowsMade(), madeAtEscape, "no row made after the Start began to close");
        openNow();
        verify(named("pivot").visible);
        verify(!results.visible);
    }

    function test_a_start_closed_while_its_rows_take_their_words_gives_them_none_as_it_turns_out() {
        Prefs.motion = "on";
        openWithManyApps();
        start.makingTime = 0;
        const sections = named("rows").children.filter(group => group.worded !== undefined);
        let wordedAtEscape = null;
        start.wordsLeftChanged.connect(() => {
            if (!start.wordsLeft || wordedAtEscape !== null)
                return;
            keyClick(Qt.Key_Escape);
            wordedAtEscape = sections.map(group => group.worded);
        });
        keyClick("e");
        tryVerify(() => closedSpy.count === 1, 10000);
        verify(wordedAtEscape !== null, "Escape came while rows took their words");
        compare(sections.map(group => group.worded), wordedAtEscape);
    }

    function test_enter_before_the_rows_of_many_hits_are_made_makes_them_at_once_and_presses_the_best_hit() {
        openWithManyApps();
        holdHits();
        keyClick("e");
        const matched = start.matching();
        const needed = start.countRows(start.matchingRows(matched));
        verify(rowsMade() < needed, "the rows not yet made");
        keyClick(Qt.Key_Return);
        compare(calls, [`launch ${matched.tiles[0].name}`]);
        compare(rowsMade(), needed, "every row made at once");
    }

    function test_the_rows_in_view_take_their_words_at_once_and_the_rest_follow_over_the_next_turns() {
        openWithManyApps();
        start.makingTime = 0;
        const shown = [];
        start.wordsLeftChanged.connect(() => {
            if (start.wordsLeft)
                shown.push({
                    worded: start.searchRows().length,
                    inView: start.rowsInView
                });
        });
        keyClick("e");
        tryVerify(() => !named("hitsFollow").running, 10000);
        verify(shown.length > 0, "some rows took their words later");
        verify(shown.every(state => state.worded === state.inView), JSON.stringify(shown));
        verify(start.rowsInView < rowsFound().length);
        compare(shownHits().rows, rowsFound());
    }

    function test_without_an_app_the_first_row_is_the_best_hit_with_enter_and_enter_acts_on_it() {
        openWithEverything();
        typeNow("sp");
        const rows = start.searchRows();
        verify(rows[0].best);
        verify(findChild(rows[0], "enterKey").visible);
        compare(findChild(rows[0], "enterKey").text, "Enter");
        compare(findChild(rows[0], "bestWord").text, "bester treffer");
        keyClick(Qt.Key_Return);
        compare(calls, ["command sperren"]);
        verify(!turner.back, "forward");
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_with_an_app_the_best_hit_is_the_app_and_the_rows_carry_no_enter() {
        openWithEverything();
        typeNow("da");
        verify(start.hitTiles()[0].best);
        for (const row of start.searchRows())
            verify(!row.best && !findChild(row, "enterKey").visible, row.text);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Dateien"]);
    }

    function test_the_search_finds_no_desktop_action_of_an_app_only_the_shells_own_commands() {
        openWithEverything();
        start.apps = searchableApps().map(app => Object.assign(app, {
                actions: [{
                        id: `desktop/${app.id}/new-window`,
                        text: "Neues Fenster",
                        keywords: [app.name],
                        app: app.id,
                        appName: app.name,
                        icon: "",
                        run: () => testCase.calls = [...testCase.calls, `action ${app.name}`]
                    }]
            }));
        typeNow("neues");
        compare(hitNames(), []);
        compare(groupNames(), []);
        verify(findChild(named("noHits"), "sentence").visible);
        start.query = "";
        typeNow("firefox");
        compare(hitNames(), ["Firefox"]);
        compare(groupNames(), [], "nothing found by the app's name beside the app");
        start.query = "";
        typeNow("sp");
        compare(rowTexts("befehle"), ["sperren"]);
        compare(calls, []);
    }

    // A–Z, a desktop's apps with rekta's own settings, and two windows, one titled as its app.
    function openOnADesktop() {
        start.apps = [
            searchableApp("Dateien", "Dateiverwaltung", ["files"]),
            searchableApp("Kalender", "Kalender", ["termine"]),
            searchableApp("Kate", "Texteditor", ["editor"]),
            searchableApp("Konsole", "Terminal", ["shell"]),
            searchableApp("Okular", "Dokumentbetrachter", ["pdf", "text"]),
            Object.assign(searchableApp("rekta einstellungen", "Settings", []), { id: "rekta-settings" }),
            searchableApp("Spectacle", "Bildschirmfoto", ["screenshot"]),
            searchableApp("Teams", "Videokonferenz", ["chat"]),
            searchableApp("Telegram", "Messenger", ["chat"]),
            searchableApp("Texte", "Notizen", ["notes"])
        ];
        start.windows = [Object.assign(fakeWindow("Karten", 20), { app: "Karten" }), Object.assign(fakeWindow("notiz.md", 10), { app: "Texte" })];
        openNow();
    }

    function test_only_apps_with_a_word_of_their_name_the_text_starts_are_tiles_and_the_others_are_rows_in_apps_before_fenster() {
        openOnADesktop();
        typeNow("te");
        compare(hitNames(), ["Teams", "Telegram", "Texte"]);
        compare(groupNames(), ["apps", "fenster"]);
        compare(rowTexts("apps"), ["Kalender", "Kate", "Konsole", "Okular", "Dateien", "rekta einstellungen"]);
        compare(rowTexts("fenster"), ["notiz.md", "Karten"]);
        const rows = start.searchRows().filter(row => row.parent.objectName === "apps");
        for (const row of rows.slice(0, 3)) {
            compare(findChild(row, "icon").source.toString(), testCase.pinkIcon, row.text);
            verify(findChild(row, "icon").visible, row.text);
        }
        const heading = findChild(findChild(named("rows"), "apps"), "heading");
        compare(heading.text, "apps");
        const tiles = start.hitTiles();
        const content = named("results").contentItem;
        compare(heading.mapToItem(content, 0, 0).y, tiles[0].mapToItem(content, 0, tiles[0].height).y + Tokens.spaceL, "space-l below the tiles");
        verify(findChild(findChild(named("rows"), "fenster"), "heading").mapToItem(rows[5], 0, 0).y >= rows[5].height, "fenster below the apps");
    }

    function test_the_tiles_stand_in_one_row_and_the_names_past_it_go_on_as_rows() {
        testCase.width = 900;
        openOnADesktop();
        start.apps = [...start.apps, searchableApp("TextMaker", "Word Processor", ["document"])];
        compare(start.searchUnits, 4);
        typeNow("te");
        compare(hitNames(), ["Teams", "Telegram", "Texte"]);
        compare(start.hitTiles().map(tile => tile.y), [0, 0, 0]);
        compare(start.hitTiles().map(tile => tile.columns), [2, 1, 1]);
        compare(rowTexts("apps"), ["TextMaker", "Kalender", "Kate", "Konsole", "Okular", "Dateien", "rekta einstellungen"]);
    }

    function test_a_window_titled_as_its_app_shows_the_name_once_and_another_shows_its_app_before_the_title() {
        openOnADesktop();
        typeNow("te");
        const windowRows = start.searchRows().filter(row => row.parent.objectName === "fenster");
        compare(windowRows.map(row => [row.lead, row.text]), [["Texte", "notiz.md"], ["", "Karten"]]);
    }

    function test_rekta_s_own_settings_show_rekta_s_tune_icon_on_their_tile_and_in_their_row() {
        openOnADesktop();
        typeNow("rek");
        const tile = start.hitTiles()[0];
        compare(findChild(tile, "name").text, "rekta einstellungen");
        const glyph = findChild(tile, "glyph");
        verify(glyph.visible);
        compare(glyph.name, "tune");
        compare(glyph.size, Tokens.tileIcon);
        verify(!findChild(tile, "icon").visible, "not the theme's icon");
        start.query = "";
        typeNow("te");
        const row = start.searchRows().find(candidate => candidate.text === "rekta einstellungen");
        verify(findChild(row, "glyph").visible);
        compare(findChild(row, "glyph").name, "tune");
        verify(!findChild(row, "icon").visible);
    }

    function test_rekta_s_own_settings_show_rekta_s_tune_icon_on_their_pinned_tile_and_in_alle_apps() {
        start.pinned = [Object.assign(fakeApp("rekta einstellungen", 1), { id: "rekta-settings" }), fakeApp("dolphin", 1)];
        openOnADesktop();
        const [own, other] = tilesIn("pinned").map(tile => findChild(tile, "glyph"));
        compare([own.visible, own.name], [true, "tune"]);
        compare([other.visible, other.name], [false, ""]);
        named("pivot").select(1);
        const letterTile = start.letterTiles().find(tile => tile.name === "rekta einstellungen");
        compare(findChild(letterTile, "glyph").name, "tune");
        verify(findChild(letterTile, "glyph").visible);
        verify(!findChild(letterTile, "icon").visible, "not the theme's icon");
    }

    function test_down_goes_from_the_tiles_through_the_app_rows_on_to_fenster_and_up_comes_back_using_every_arrow() {
        openOnADesktop();
        typeNow("te");
        const tiles = start.hitTiles();
        const rows = start.searchRows();
        compare(rows.map(row => row.text), ["Kalender", "Kate", "Konsole", "Okular", "Dateien", "rekta einstellungen", "notiz.md", "Karten"]);
        keyClick(Qt.Key_Down);
        verify(tiles[0].activeFocus);
        for (const row of rows) {
            keyClick(Qt.Key_Down);
            verify(row.activeFocus, row.text);
        }
        keyClick(Qt.Key_Down);
        verify(rows[7].activeFocus, "the last row stays");
        for (let at = 6; at >= 0; at--) {
            keyClick(Qt.Key_Up);
            verify(rows[at].activeFocus, rows[at].text);
        }
        keyClick(Qt.Key_Up);
        verify(tiles[0].activeFocus, "from the first app row back to the best hit");
        compare(passed, [], "the Start used every arrow");
        keyClick(Qt.Key_F5);
        compare(passed, [Qt.Key_F5], "a key it does not use goes on");
    }

    function test_an_app_row_starts_its_app_and_the_start_turns_out_forward() {
        Prefs.motion = "on";
        openOnADesktop();
        typeNow("te");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        verify(start.searchRows()[0].activeFocus);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Kalender"]);
        verify(!turner.back, "forward");
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_with_only_app_rows_the_first_is_the_best_hit_and_enter_starts_it() {
        openOnADesktop();
        typeNow("termin");
        compare(hitNames(), []);
        compare(rowTexts("apps"), ["Kalender", "Konsole"]);
        verify(start.searchRows()[0].best);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Kalender"]);
    }

    function test_a_text_found_only_inside_names_gives_no_tile_and_the_first_app_row_is_the_best_hit_with_enter() {
        openOnADesktop();
        typeNow("ate");
        compare(hitNames(), []);
        compare(groupNames(), ["apps"]);
        compare(rowTexts("apps"), ["Dateien", "Kate"]);
        const rows = start.searchRows();
        verify(rows[0].best);
        verify(findChild(rows[0], "enterKey").visible);
        verify(!rows[1].best);
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Dateien"]);
    }

    function test_the_best_row_is_the_first_of_the_first_group_that_has_one() {
        openWithEverything();
        typeNow("zeit");
        compare(groupNames(), ["einstellungen", "befehle"]);
        verify(start.searchRows()[0].best);
        compare(start.searchRows()[0].text, "Datum und Zeit");
        compare(start.searchRows().filter(row => row.best).length, 1);
    }

    function test_a_window_hit_brings_the_window_forward_and_the_start_turns_out_forward() {
        Prefs.motion = "on";
        openWithEverything();
        typeNow("build");
        keyClick(Qt.Key_Return);
        compare(calls, ["activate konsole: build"]);
        verify(turner.running);
        verify(!turner.back, "forward");
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, ["activate konsole: build"], "the window that had the keyboard is not activated");
    }

    function test_ton_and_a_number_is_a_command_that_says_what_it_sets() {
        openWithEverything();
        typeNow("ton 30");
        compare(rowTexts("befehle"), ["ton auf 30 %"]);
        keyClick(Qt.Key_Return);
        compare(calls, ["command ton auf 30 %"]);
    }

    function test_settings_pages_start_through_the_model_and_the_start_closes() {
        openWithEverything();
        typeNow("blue");
        keyClick(Qt.Key_Return);
        compare(calls, ["launch Bluetooth"]);
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_arrows_go_from_the_line_into_the_tiles_and_on_into_the_rows_and_back() {
        openWithEverything();
        typeNow("da");
        const tile = start.hitTiles()[0];
        const rows = start.searchRows();
        keyClick(Qt.Key_Down);
        verify(tile.activeFocus);
        keyClick(Qt.Key_Down);
        verify(rows[0].activeFocus, "from the tiles into the first row");
        keyClick(Qt.Key_Down);
        verify(rows[1].activeFocus);
        keyClick(Qt.Key_Down);
        verify(rows[2].activeFocus);
        keyClick(Qt.Key_Down);
        verify(rows[3].activeFocus);
        keyClick(Qt.Key_Down);
        verify(rows[3].activeFocus, "the last row stays");
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Up);
        verify(tile.activeFocus, "up through the rows back to the tiles");
        keyClick(Qt.Key_Up);
        verify(named("typed").activeFocus, "and on to the line");
    }

    function test_without_an_app_up_from_the_first_row_goes_to_the_line_and_enter_or_space_acts_on_the_row_in_focus() {
        Prefs.motion = "on";
        openWithEverything();
        typeNow("zeit");
        const rows = start.searchRows();
        keyClick(Qt.Key_Down);
        verify(rows[0].activeFocus);
        keyClick(Qt.Key_Up);
        verify(named("typed").activeFocus);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        verify(rows[1].activeFocus);
        keyClick(Qt.Key_Space);
        compare(calls, ["command zeit anzeigen"]);
        compare(start.query, "zeit", "the space acted and typed nothing");
    }

    function test_typing_from_a_row_goes_on_in_the_line_and_escape_closes() {
        openWithEverything();
        typeNow("zeit");
        keyClick(Qt.Key_Down);
        verify(start.searchRows()[0].activeFocus);
        typeNow("x");
        compare(start.query, "zeitx");
        verify(named("typed").activeFocus);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_a_click_on_a_row_acts_on_it() {
        openWithEverything();
        typeNow("blue");
        mouseClick(start.searchRows()[0]);
        compare(calls, ["launch Bluetooth"]);
    }

    function test_with_nothing_found_of_any_kind_rekta_s_empty_sentence_stands_and_with_a_row_it_does_not() {
        openWithEverything();
        typeNow("q");
        verify(named("noHits").visible);
        compare(findChild(named("noHits"), "sentence").text, "nichts zum hingehen oder ausführen passt zu „q“.");
        compare(start.searchRows().length, 0);
        start.query = "";
        typeNow("blue");
        verify(!named("noHits").visible, "a settings page is something");
    }

    function test_erasing_the_text_takes_the_rows_with_it() {
        openWithEverything();
        typeNow("sp");
        verify(start.searchRows().length > 0);
        Prefs.motion = "off";
        start.query = "";
        Prefs.motion = "system";
        compare(start.searchRows().length, 0);
        compare(groupNames(), []);
    }

    function test_a_calculation_shows_its_result_as_the_best_hit_and_enter_copies_it_and_closes_the_start() {
        openWithEverything();
        start.copy = text => testCase.calls = [...testCase.calls, `copy ${text}`];
        typeNow("2+3*4");
        compare(groupNames(), ["rechnen"]);
        compare(rowTexts("rechnen"), ["= 14"]);
        const row = start.searchRows()[0];
        verify(row.best);
        verify(findChild(row, "enterKey").visible);
        verify(!named("noHits").visible);
        keyClick(Qt.Key_Return);
        compare(calls, ["copy 14"]);
        verify(!turner.back, "forward");
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_a_calculation_reads_and_writes_the_locale_s_decimal_separator() {
        start.decimalPoint = ",";
        openWithApps();
        typeNow("1,5*3");
        compare(rowTexts("rechnen"), ["= 4,5"]);
    }

    function test_a_division_by_zero_shows_no_result_and_nothing_found() {
        openWithApps();
        typeNow("1/0");
        compare(groupNames(), []);
        verify(named("noHits").visible);
    }

    // KDE's default web search, as WebSearch reads it, and the browser it opens in.
    function openWithAWebSearch() {
        start.webSearch = "https://search.example/?q=\\{@}&t=kde";
        start.openUrl = url => testCase.calls = [...testCase.calls, `open ${url}`];
        openWithEverything();
    }

    function test_with_nothing_found_a_web_search_for_the_text_without_its_outer_spaces_stands_below_rekta_s_sentence_with_enter() {
        openWithAWebSearch();
        typeNow("qq x ");
        verify(named("noHits").visible);
        compare(findChild(named("noHits"), "sentence").text, "nichts zum hingehen oder ausführen passt zu „qq x“.");
        const rows = start.searchRows();
        compare(rows.map(row => row.text), ["„qq x“ im web suchen"]);
        verify(rows[0].best);
        verify(findChild(rows[0], "enterKey").visible);
        keyClick(Qt.Key_Return);
        compare(calls, ["open https://search.example/?q=qq%20x&t=kde"]);
        verify(!turner.back, "forward");
        tryVerify(() => closedSpy.count === 1, 3000);
    }

    function test_the_way_on_stands_space_s_below_the_sentence_within_the_empty_region_at_the_line_s_edge() {
        openWithAWebSearch();
        typeNow("qq");
        const empty = named("noHits");
        const sentence = findChild(empty, "sentence");
        const row = start.searchRows()[0];
        const top = row.mapToItem(empty, 0, 0).y;
        compare(top, sentence.y + sentence.height + Tokens.spaceS);
        compare(empty.height, top + row.height + Tokens.spaceM);
        compare(row.mapToItem(start, 0, 0).x, named("typed").mapToItem(start, 0, 0).x);
    }

    function test_down_goes_from_the_line_into_the_way_on_up_back_and_enter_there_acts_on_it() {
        openWithAWebSearch();
        typeNow("qq");
        const row = start.searchRows()[0];
        keyClick(Qt.Key_Down);
        verify(row.activeFocus);
        keyClick(Qt.Key_Up);
        verify(named("typed").activeFocus);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(calls, ["open https://search.example/?q=qq&t=kde"]);
    }

    function test_escape_on_the_way_on_closes_the_start_without_searching_the_web() {
        openWithAWebSearch();
        typeNow("qq");
        keyClick(Qt.Key_Down);
        verify(start.searchRows()[0].activeFocus);
        keyClick(Qt.Key_Escape);
        tryVerify(() => closedSpy.count === 1, 3000);
        compare(calls, []);
    }

    function test_a_hit_of_any_kind_takes_the_way_on_away() {
        openWithAWebSearch();
        typeNow("qq");
        compare(start.searchRows().length, 1);
        Prefs.motion = "off";
        start.query = "";
        Prefs.motion = "system";
        typeNow("sp");
        compare(start.searchRows().map(row => row.text), ["sperren"]);
    }

    function test_without_a_web_search_nothing_found_has_no_way_on() {
        openWithEverything();
        typeNow("qq");
        verify(named("noHits").visible);
        compare(start.searchRows(), []);
    }

    function test_a_row_that_takes_the_focus_scrolls_into_view() {
        start.windows = Array.from({ length: 40 }, (_, i) => fakeWindow(`fenster ${i}`, i));
        openWithApps();
        typeNow("fenster");
        const results = named("results");
        for (let i = 0; i < 30; i++)
            keyClick(Qt.Key_Down);
        const row = start.searchRows().find(candidate => candidate.activeFocus);
        verify(row);
        const top = row.mapToItem(results, 0, 0).y;
        verify(top >= 0 && top + row.height <= results.height, `whole in view at ${top}`);
    }

    function test_contact_sheet_of_the_search_with_every_kind() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const backdrop = createTemporaryObject(backdropComponent, testCase);
            const sheet = createTemporaryObject(startComponent, backdrop);
            sheet.windows = [fakeWindow("konsole: build", 10), fakeWindow("Dateien — home", 30)];
            sheet.settings = settingsPages();
            sheet.commands = fakeCommands();
            sheet.apps = searchableApps();
            Prefs.motion = "off";
            sheet.open();
            keyClick("d");
            keyClick("a");
            hitsFollowedIn(sheet);
            Prefs.motion = "system";
            saveSearchImage(sheet, backdrop, `start-search-everything-${theme}.png`);
            compare(sheet.query, "da", theme);
        }
    }

    function test_contact_sheet_of_the_search_with_a_row_as_the_best_hit() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const backdrop = createTemporaryObject(backdropComponent, testCase);
            const sheet = createTemporaryObject(startComponent, backdrop);
            sheet.windows = [fakeWindow("konsole: build", 10), fakeWindow("Dateien — home", 30)];
            sheet.settings = settingsPages();
            sheet.commands = fakeCommands();
            sheet.apps = searchableApps();
            Prefs.motion = "off";
            sheet.open();
            for (const letter of "zeit")
                keyClick(letter);
            keyClick(Qt.Key_Down);
            hitsFollowedIn(sheet);
            Prefs.motion = "system";
            saveSearchImage(sheet, backdrop, `start-search-row-best-${theme}.png`);
            compare(sheet.query, "zeit", theme);
        }
    }

    // The search for `text` as start-search-<name>-<theme>.png, with the first hit in focus if `focusFirst`.
    function saveSearchSheet(theme: string, text: string, name: string, focusFirst: bool) {
        Prefs.theme = theme;
        const backdrop = createTemporaryObject(backdropComponent, testCase);
        const sheet = createTemporaryObject(startComponent, backdrop);
        sheet.apps = searchableApps();
        sheet.webSearch = "https://search.example/?q=\\{@}";
        Prefs.motion = "off";
        sheet.open();
        for (const character of text)
            keyClick(character);
        if (focusFirst)
            keyClick(Qt.Key_Down);
        hitsFollowedIn(sheet);
        Prefs.motion = "system";
        saveSearchImage(sheet, backdrop, `start-search-${name}-${theme}.png`);
        compare(sheet.query, text, `${name} ${theme}`);
    }

    function test_contact_sheet_of_a_calculation_and_of_the_way_on() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            saveSearchSheet(theme, "(2+3)*4", "calc", false);
            saveSearchSheet(theme, "qq x", "way-on", true);
        }
    }

    function test_the_rows_and_their_headings_stand_at_the_edge_of_the_line_and_the_tiles_without_an_indent() {
        openWithEverything();
        typeNow("da");
        const edge = named("typed").mapToItem(start, 0, 0).x;
        compare(start.hitTiles()[0].mapToItem(start, 0, 0).x, edge, "the tile");
        for (const name of groupNames())
            compare(findChild(findChild(named("rows"), name), "heading").mapToItem(start, 0, 0).x, edge, `heading ${name}`);
        for (const row of start.searchRows())
            compare(row.mapToItem(start, 0, 0).x, edge, `row ${row.text}`);
    }

    function test_every_text_of_the_rows_starts_at_one_edge_with_an_icon_or_without() {
        openWithEverything();
        typeNow("da");
        const edges = start.searchRows().map(row => findChild(row, "label").mapToItem(start, 0, 0).x);
        verify(edges.length >= 4, `${edges.length} rows`);
        verify(edges.every(x => x === edges[0]), `${edges}`);
        compare(findChild(start.searchRows()[0], "icon").mapToItem(start, 0, 0).x, named("typed").mapToItem(start, 0, 0).x, "the icon at the edge");
    }

    function test_the_empty_sentence_stands_only_when_no_kind_has_a_hit() {
        openWithEverything();
        for (const text of ["fi", "build", "blue", "sp", "da"]) {
            Prefs.motion = "off";
            start.query = "";
            Prefs.motion = "system";
            typeNow(text);
            verify(!named("noHits").visible, `"${text}" finds something and shows no sentence`);
        }
        Prefs.motion = "off";
        start.query = "";
        Prefs.motion = "system";
        typeNow("qq");
        verify(named("noHits").visible);
    }

    function test_the_focus_ring_of_a_row_stands_outside_it_clear_of_the_icon_and_whole_in_view() {
        openWithEverything();
        typeNow("zeit");
        keyClick(Qt.Key_Down);
        const row = start.searchRows()[0];
        verify(row.activeFocus);
        const ring = findChild(row, "ring");
        verify(ring.visible);
        const icon = findChild(row, "icon");
        const outer = ring.mapToItem(start, 0, 0).x;
        verify(outer + ring.border.width <= icon.mapToItem(start, 0, 0).x, "the ring's inner edge is left of the icon");
        verify(outer >= named("results").mapToItem(start, 0, 0).x, "not clipped at the left");
    }

    function test_a_command_with_a_key_shows_it_as_a_key_hint_and_one_without_shows_none() {
        openWithEverything();
        typeNow("s");
        const keyed = start.searchRows().find(row => row.text === "sperren");
        verify(findChild(keyed, "key").visible);
        compare(findChild(keyed, "key").text, "Meta L");
        const plain = start.searchRows().find(row => row.text === "dunkel an") ?? start.searchRows().find(row => row.text !== "sperren");
        verify(!findChild(plain, "key").visible);
        for (const row of start.searchRows().filter(candidate => candidate.text !== "sperren"))
            verify(!findChild(row, "key").visible, row.text);
    }

    function test_contact_sheet_of_a_command_with_its_key_as_the_best_hit() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const backdrop = createTemporaryObject(backdropComponent, testCase);
            const sheet = createTemporaryObject(startComponent, backdrop);
            sheet.commands = fakeCommands();
            sheet.apps = searchableApps();
            Prefs.motion = "off";
            sheet.open();
            keyClick("s");
            keyClick("p");
            keyClick(Qt.Key_Down);
            hitsFollowedIn(sheet);
            Prefs.motion = "system";
            saveSearchImage(sheet, backdrop, `start-search-command-key-${theme}.png`);
            compare(sheet.query, "sp", theme);
        }
    }

    function test_a_row_scrolled_to_the_list_s_edge_keeps_its_whole_ring_in_view() {
        start.windows = Array.from({ length: 40 }, (_, i) => fakeWindow(`fenster ${i}`, i));
        openWithApps();
        typeNow("fenster");
        const results = named("results");
        for (let i = 0; i < 30; i++)
            keyClick(Qt.Key_Down);
        const ring = findChild(start.searchRows().find(row => row.activeFocus), "ring");
        const top = ring.mapToItem(results, 0, 0).y;
        verify(top >= 0 && top + ring.height <= results.height, `the ring from ${top} to ${top + ring.height} of ${results.height}`);
    }

    function searchField(): var {
        return named("searchField");
    }

    function fieldInput(): var {
        return findChild(searchField(), "input");
    }

    function baselineIn(item: var): real {
        return item.mapToItem(start, 0, item.baselineOffset).y;
    }

    function test_the_start_place_shows_rekta_s_search_field_at_the_end_of_the_pivot_s_row_on_the_titles_baseline() {
        openNow();
        const field = searchField();
        verify(field.visible);
        verify(!fieldInput().activeFocus, "it shows without the focus");
        const at = field.mapToItem(start, 0, 0);
        compare(at.x + field.width, named("panorama").contentEnd, "at the trailing end of the pivot's row, with the last column");
        compare(field.width, Geometry.searchMaxWidth);
        compare(field.height, Tokens.controlHeight);
        compare(baselineIn(field), baselineIn(findChild(named("pivot"), "word")));
        verify(at.y + field.height <= named("sectionStrip").y, "above the strip");
        compare(findChild(field, "placeholder").text, "suchen");
        const magnifier = findChild(field, "magnifier");
        compare(magnifier.name, "search");
        compare([magnifier.x, magnifier.width, magnifier.y + magnifier.height / 2], [Geometry.searchIconStart, Geometry.searchIconSize, field.height / 2]);
        compare(fieldInput().leftPadding, Geometry.searchPaddingStart);
        compare([field.color, field.border.color, field.border.width, field.radius], [Tokens.color.bg, Tokens.color.textContrastMedium, Geometry.inputBorder, 0]);
    }

    function test_the_search_field_ends_with_the_last_column_once_that_reaches_into_the_inset() {
        const panorama = named("panorama");
        const field = searchField();
        const ends = [];
        for (let width = 1200; width <= 1900; width += 4) {
            testCase.width = width;
            openNow();
            const last = panorama.contentEnd;
            const reaches = panorama.fit && last > width - 2 * Tokens.spaceXl;
            compare(field.mapToItem(start, field.width, 0).x, reaches ? Math.min(last, width) : width - Tokens.spaceXl, `${width}`);
            ends.push(reaches && last !== width - Tokens.spaceXl);
            start.close(null);
        }
        verify(ends.includes(true), "premise: at some width the columns end past the inset line");
        verify(ends.includes(false), "premise: at some width they do not");
    }

    function test_at_the_narrowest_sideways_width_the_field_keeps_clear_of_the_pivot_s_titles() {
        testCase.width = Tokens.bpSidewaysScrollMin;
        openNow();
        verify(named("panorama").sideways);
        const last = findChild(named("pivot"), "title-1");
        const titlesEnd = last.mapToItem(start, last.width, 0).x;
        verify(searchField().mapToItem(start, 0, 0).x - titlesEnd >= Tokens.spaceL, `titles end at ${titlesEnd}`);
    }

    function test_stacked_the_field_stands_under_the_pivot_at_the_leading_edge_space_m_above_the_strip() {
        for (const width of [720, 375]) {
            testCase.width = width;
            openNow();
            verify(!named("panorama").sideways);
            const field = searchField();
            const strip = named("sectionStrip");
            compare(field.mapToItem(start, 0, 0), Qt.point(Tokens.spaceM, named("pivot").height), `${width}`);
            compare(field.width, Math.min(Geometry.searchMaxWidth, width - 2 * Tokens.spaceM), `${width}`);
            compare(strip.y, field.y + field.height + Tokens.spaceM, `${width}`);
            compare(named("panorama").y, strip.y + strip.height, `${width}`);
            start.close(null);
        }
    }

    function test_a_pointer_press_in_the_field_puts_the_focus_in_it_with_its_ring_and_frame() {
        openNow();
        mouseClick(searchField());
        verify(fieldInput().activeFocus);
        verify(findChild(searchField(), "ring").visible);
        compare(searchField().border.color, Tokens.color.textPrimary);
        compare(start.query, "");
        verify(searchField().visible);
    }

    function test_a_finger_tap_in_the_field_puts_the_focus_in_it_for_the_on_screen_keyboard() {
        openNow();
        const touch = touchEvent(start);
        const at = searchField().mapToItem(start, searchField().width / 2, searchField().height / 2);
        touch.press(0, start, at.x, at.y).commit();
        touch.release(0, start, at.x, at.y).commit();
        verify(fieldInput().activeFocus);
        verify(start.wanted, "a tap does not close the Start");
    }

    function test_typing_in_the_field_turns_it_into_the_title_with_suche_and_the_line_takes_the_keys() {
        openWithApps();
        mouseClick(searchField());
        keyClick("f");
        verify(named("searchTitle").visible);
        compare(named("typed").text, "f");
        compare(searchField().text, "", "the field holds nothing itself");
        verify(named("typed").activeFocus);
        hitsFollowed();
        verify(!named("startPlace").visible);
        keyClick("i");
        compare(start.query, "fi");
        hitsFollowed();
        compare(hitNames(), ["Filelight", "Firefox"]);
    }

    function test_text_an_input_method_puts_in_the_field_starts_the_search_and_spaces_alone_do_not() {
        openWithApps();
        mouseClick(searchField());
        searchField().text = " ";
        compare([start.query, searchField().text], ["", ""]);
        verify(!start.searching);
        searchField().text = "kon";
        compare(start.query, "kon");
        verify(start.searching);
        compare(searchField().text, "");
    }

    function test_erasing_the_search_brings_the_field_back_with_the_focus_in_it() {
        openWithApps();
        mouseClick(searchField());
        keyClick("f");
        tryVerify(() => named("typed").activeFocus);
        keyClick(Qt.Key_Backspace);
        tryVerify(() => searchField().visible);
        verify(!named("searchTitle").visible);
        verify(fieldInput().activeFocus);
        keyClick("k");
        compare(start.query, "k", "typing on searches again");
    }

    function test_escape_with_back_clears_the_search_to_the_field_and_in_the_empty_field_closes_the_start() {
        openWithApps();
        start.searchEscape = "back";
        mouseClick(searchField());
        keyClick("f");
        keyClick(Qt.Key_Escape);
        tryVerify(() => searchField().visible);
        compare(start.query, "");
        verify(fieldInput().activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!start.wanted);
        compare(passed, [], "the Start used both");
    }

    function test_tab_goes_from_the_pivot_to_the_field_and_on_to_the_strip_and_back_the_same_way() {
        start.width = 1200;
        openNow();
        named("pivot").forceActiveFocus();
        keyClick(Qt.Key_Tab);
        verify(fieldInput().activeFocus);
        keyClick(Qt.Key_Tab);
        verify(named("sectionStrip").activeFocus);
        keyClick(Qt.Key_Backtab);
        verify(fieldInput().activeFocus);
        keyClick(Qt.Key_Backtab);
        verify(named("pivot").activeFocus);
    }

    function test_in_the_field_left_and_right_stay_down_goes_to_the_strip_up_to_the_pivot_and_other_keys_go_on() {
        start.width = 1200;
        openNow();
        mouseClick(searchField());
        for (const key of [Qt.Key_Left, Qt.Key_Right]) {
            keyClick(key);
            verify(fieldInput().activeFocus);
            compare(named("pivot").currentIndex, 0);
        }
        keyClick(Qt.Key_Down);
        verify(named("sectionStrip").activeFocus);
        mouseClick(searchField());
        keyClick(Qt.Key_Up);
        verify(named("pivot").activeFocus);
        mouseClick(searchField());
        keyClick(Qt.Key_F5);
        compare(passed, [Qt.Key_F5], "only the key the Start has no use for");
    }

    function test_the_field_turns_in_as_one_part_of_the_start_place_and_is_not_in_alle_apps() {
        openNow();
        verify(start.partsIn(named("startPlace")).includes(searchField()));
        named("pivot").select(1);
        tryVerify(() => named("apps").visible && !named("startPlace").visible);
        verify(!searchField().visible);
        verify(!start.partsIn(named("apps")).includes(searchField()));
    }

    function test_the_placeholder_and_the_magnifier_take_rekta_s_colours_and_read_at_4_5_to_1_on_the_field() {
        const luminance = colour => {
            const channel = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
            return 0.2126 * channel(colour.r) + 0.7152 * channel(colour.g) + 0.0722 * channel(colour.b);
        };
        const ratio = (a, b) => (Math.max(luminance(a), luminance(b)) + 0.05) / (Math.min(luminance(a), luminance(b)) + 0.05);
        for (const [theme, moreContrast] of [["light", false], ["dark", false], ["light", true], ["dark", true]]) {
            Prefs.theme = theme;
            Tokens.moreContrast = moreContrast;
            start = createTemporaryObject(startComponent, testCase);
            openNow();
            const field = searchField();
            const placeholder = findChild(field, "placeholder").color;
            const magnifier = findChild(field, "magnifier").color;
            compare(placeholder, Tokens.color.textContrastMedium, theme);
            compare(magnifier, Tokens.color.textContrastHigh, theme);
            const label = `${theme}${moreContrast ? " under more contrast" : ""}`;
            verify(ratio(placeholder, field.color) >= 4.5, `${label}: placeholder at ${ratio(placeholder, field.color).toFixed(2)}:1`);
            verify(ratio(magnifier, field.color) >= 4.5, `${label}: magnifier at ${ratio(magnifier, field.color).toFixed(2)}:1`);
        }
    }

    function test_in_motion_the_line_takes_the_keys_from_the_field_at_once_while_the_place_leaves() {
        openWithApps();
        Prefs.motion = "on";
        mouseClick(searchField());
        keyClick("f");
        verify(named("startPlace").visible && named("searchTitle").visible, "the place is still on its way out");
        verify(named("typed").activeFocus);
        verify(!searchField().inputFocus);
        keyClick("i");
        compare(start.query, "fi");
        compare(searchField().text, "");
        keyClick(Qt.Key_Backspace);
        keyClick(Qt.Key_Backspace);
        tryVerify(() => searchField().inputFocus);
        verify(searchField().visible);
    }

    function test_typing_in_the_field_while_the_start_turns_out_searches_nothing() {
        openWithApps();
        Prefs.motion = "on";
        mouseClick(searchField());
        start.close(null);
        verify(turner.running);
        keyClick("f");
        compare(start.query, "");
        tryVerify(() => !start.shown, 3000);
        compare(closedSpy.count, 1);
        verify(!start.searching);
    }

    function test_called_back_after_a_launch_the_start_again_knows_the_window_that_had_the_keyboard() {
        Prefs.motion = "on";
        start.windows = windowsWithTheDocsActive();
        openWithApps();
        const back = start.returnTo;
        verify(back !== "", "premise: a window had the keyboard");
        typeNow("k");
        keyClick(Qt.Key_Return);
        tryVerify(() => start.phase === "closing", 2000);
        verify(turner.running);
        compare(start.returnTo, "", "premise: the launched app is to get it");
        start.open();
        compare(start.returnTo, back);
    }
}
