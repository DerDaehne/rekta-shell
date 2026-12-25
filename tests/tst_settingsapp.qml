pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import DBusCounterpart
import Rekta
import RektaShell.Picture
import Settings
import SettingsApp
import "ContactSheets.js" as ContactSheets
import "Landing.js" as Landing
import "RingCut.js" as RingCut

TestCase {
    id: testCase

    name: "SettingsApp"
    visible: true
    when: windowShown
    width: 1000
    height: 700

    property SettingsView view: null

    SignalSpy {
        id: closeSpy

        target: testCase.view
        signalName: "closeRequested"
    }

    SignalSpy {
        id: pictureWantedSpy

        target: testCase.view
        signalName: "pictureWanted"
    }

    SignalSpy {
        id: announcedSpy

        target: testCase.view
        signalName: "announced"
    }

    SignalSpy {
        id: measuredSpy

        target: testCase.view?.groundCheck ?? null
        signalName: "measured"
    }

    FileFixture {
        id: files
    }

    // The view inside a plain item, as Quickshell's window holds its content: nothing there gives the view the focus.
    // The app's settings write into a file that the shell's settings read too, as the two processes share one.
    Component {
        id: hostComponent

        Item {
            id: hostRoot

            property alias view: inner
            property alias app: appSettings
            property alias shell: shellSettings
            property alias backdrop: ground
            property alias shellPicture: ownPicture
            property var runs: []
            property string kdeglobals: ""
            property var tiling: testCase.tilingFacts({})
            // Plasma as it answers the tool: the system's scheme follows the theme asked for.
            property bool daemon: true

            width: 900
            height: 600

            Layers {
                id: appSettings

                writable: true
                onWriteRequested: text => {
                    userText = text;
                    shellSettings.userText = text;
                }
            }

            // The shell follows its settings as shell.qml binds them.
            Binding {
                target: Prefs
                property: "contrast"
                value: shellSettings.value("contrast")
            }

            Binding {
                target: Prefs
                property: "transparency"
                value: shellSettings.value("transparency")
            }

            Binding {
                target: Prefs
                property: "ground"
                value: shellSettings.value("ground")
            }

            Binding {
                target: Prefs
                property: "accent"
                value: shellSettings.accent
            }

            Binding {
                target: Prefs
                property: "theme"
                value: shellSettings.theme
            }

            Layers {
                id: shellSettings
            }

            FakeStartFile {
                id: pins
            }

            OwnPicture {
                id: ownPicture

                chosen: shellSettings.value("background") === "picture"
                path: shellSettings.value("backgroundPicture")
            }

            // The shell's ground, as Ground draws it.
            Backdrop {
                id: ground

                readonly property var shown: shellSettings.value("background") === "sky" ? inner.sky : shellSettings.value("background") === "picture" ? ownPicture : null

                anchors.fill: parent
                solid: shellSettings.value("background") !== "rekta"
                picture: shown?.url ?? ""
                pictureSize: shown?.size ?? Qt.size(0, 0)
                pictureTurned: shown === ownPicture && ownPicture.turned
            }

            SettingsView {
                id: inner

                anchors.fill: parent
                settings: appSettings
                startFile: pins
                kdeglobals: hostRoot.kdeglobals
                tiling: hostRoot.tiling
                onRun: command => {
                    hostRoot.runs.push(command);
                    if (hostRoot.daemon)
                        Prefs.systemColorScheme = command[2].includes("dark") ? Qt.ColorScheme.Dark : Qt.ColorScheme.Light;
                }
            }
        }
    }

    Component {
        id: fieldComponent

        Field {
            label: "farbe"
            width: 200
        }
    }

    // What the machine says about tiling: installed, in the rekta session, and nothing in either kwinrc.
    function tilingFacts(changes: var): var {
        return Object.assign({
            installed: true,
            kwinrc: "",
            option: "[Plugins]\nkrohnkiteEnabled=true\n",
            shortcut: "Super+U",
            inRekta: true
        }, changes);
    }

    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var host: null

    function init() {
        KeyboardHand.leads = true;
        KeyboardHand.keyed = false;
        host = createTemporaryObject(hostComponent, testCase);
        view = host.view;
        closeSpy.clear();
        pictureWantedSpy.clear();
        announcedSpy.clear();
        measuredSpy.clear();
        waitForRendering(view);
    }

    function cleanup() {
        Prefs.density = "auto";
        Prefs.motion = "system";
        Prefs.systemMoreContrast = false;
        Prefs.systemReducedTransparency = false;
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
    }

    function pivot(): var {
        return findChild(view, "pivot");
    }

    function turner(): var {
        return findChild(view, "turn");
    }

    function page(index: int): var {
        return findChild(view, `page-${index}`);
    }

    function groupAt(name: string): var {
        return findChild(view, `group-${name}`);
    }

    // The software renderer repaints only what changed, so a part that glided out of a place can stay in the grab as stale
    // pixels long after the turn; a resized window repaints whole.
    function repaintWhole() {
        host.width -= 1;
        waitForRendering(view);
        host.width += 1;
        waitForRendering(view);
    }

    // Every place in light, dark, black and black with more contrast, sideways and stacked.
    function test_contact_sheet() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark", "black", "black-contrast"]) {
            Prefs.systemColorScheme = theme === "light" ? Qt.ColorScheme.Light : Qt.ColorScheme.Dark;
            host.app.set("ground", theme.startsWith("black") ? "black" : "normal");
            host.app.set("contrast", theme === "black-contrast" ? "more" : "normal");
            for (const columns of [2, 1]) {
                host.width = columns === 2 ? 900 : Tokens.bpSidewaysScrollMin - 1;
                for (let place = 0; place < view.places.length; place++) {
                    pivot().select(place);
                    tryVerify(() => page(place).visible && !turner().running);
                    repaintWhole();
                    grabImage(view).save(`settingsapp-sheet-${theme}-${columns}-${place}.png`);
                }
            }
        }
    }

    // The place "fenster" at the window's smallest width and stacked, light and dark: nothing chosen, over a kwinrc of the
    // person's own, chosen here over it, and not installed.
    function test_contact_sheet_of_the_place_fenster() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        const kwinrc = "[Plugins]\nkrohnkiteEnabled=true\n[Script-krohnkite]\nscreenDefaultLayout=:btree\nscreenGapTop=4\n";
        const states = {
            plain: {},
            own: { kwinrc: kwinrc },
            chosen: { kwinrc: kwinrc },
            missing: { installed: false, inRekta: false, option: "" }
        };
        view.parent.height = 860;
        turnTo(3);
        for (const theme of ["light", "dark"]) {
            Prefs.systemColorScheme = theme === "light" ? Qt.ColorScheme.Light : Qt.ColorScheme.Dark;
            for (const state in states) {
                host.tiling = tilingFacts(states[state]);
                host.app.userText = state === "chosen" ? '{"tilingWide":"columns","tilingGap":"narrow"}' : "";
                for (const width of [view.minimumWidth, 400]) {
                    host.width = width;
                    repaintWhole();
                    grabImage(view).save(`settingsapp-fenster-${theme}-${width}-${state}.png`);
                }
            }
        }
    }

    function test_the_places_are_aussehen_start_steuerung_fenster_and_sitzung_in_a_nav_strip() {
        compare(Array.from(pivot().titles), ["aussehen", "start", "steuerung", "fenster", "sitzung"]);
        compare(pivot().level, "nav");
        compare(pivot().currentIndex, 0);
    }

    function test_the_window_title_names_the_place_then_the_app() {
        compare(view.windowTitle, "aussehen · rekta einstellungen");
        pivot().select(4);
        compare(view.windowTitle, "sitzung · rekta einstellungen");
    }

    function test_choosing_a_place_turns_to_its_page_and_hides_the_one_before() {
        verify(page(0).visible);
        verify(!page(1).visible);
        pivot().select(1);
        verify(turner().running);
        verify(page(0).visible);
        tryVerify(() => page(1).visible && !page(0).visible);
        compare(view.shownPlace, 1);
    }

    function shiftOf(item: Item): real {
        const shift = Array.from(item.transform).find(transform => (transform as Translate) !== null) as Translate;
        return shift?.x ?? 0;
    }

    // The place change to `index`, its clock stopped at its start.
    function changeHeld(index: int) {
        pivot().select(index);
        turner().paused = true;
    }

    function wavesNow(): var {
        return turner().arrivingTurns.map(turn => [turn.part.item.objectName, turn.at, turn.duration, turn.fade]);
    }

    function test_a_place_change_glides_32_px_out_in_150_ms_then_32_px_in_in_600_group_by_group_75_ms_apart() {
        // In one column all three groups are in sight only part of the way down.
        findChild(page(0), "scroll-0").contentY = 200;
        changeHeld(1);
        const leaving = ["farben", "hintergrund", "abstände"].map(groupAt);
        compare(turner().leavingTurns.map(turn => [turn.part.item.objectName, turn.at, turn.duration]), [["group-farben", 0, 150], ["group-hintergrund", 0, 150], ["group-abstände", 0, 150]]);
        let before = 0;
        for (let time = 0; time < 150; time += 1000 / 240) {
            turner().elapsed = time;
            const gone = Landing.at(time / 150, [0.4, 0, 0.5, 1]);
            for (const group of leaving) {
                fuzzyCompare(shiftOf(group), -32 * gone, 0.5, `${group.objectName} at ${time} ms`);
                fuzzyCompare(group.opacity, 1 - gone, 0.02, `${group.objectName} at ${time} ms`);
            }
            verify(shiftOf(leaving[0]) <= before, `at ${time} ms: never back`);
            before = shiftOf(leaving[0]);
        }
        compare(shiftOf(pivot()), 0, "the strip of places stands");
        turner().elapsed = 150;
        verify(page(1).visible && !page(0).visible);
        compare(wavesNow(), [["group-suche", 150, 600, 250], ["group-angeheftet", 225, 600, 250], ["group-zuletzt", 300, 600, 250]]);
        for (let time = 0; time < 600; time += 1000 / 240) {
            turner().elapsed = 225 + time;
            fuzzyCompare(shiftOf(groupAt("angeheftet")), 32 * (1 - Landing.at(time / 600, [0.1, 0.9, 0.2, 1])), 0.4, `at ${time} ms`);
        }
        turner().elapsed = 900;
        verify(!turner().running);
    }

    function test_back_the_place_goes_to_the_right_and_the_other_comes_from_the_left_and_right_to_left_mirrors_both_data() {
        return [{ tag: "left to right", mirrored: false, way: 32 }, { tag: "right to left", mirrored: true, way: -32 }];
    }

    function test_back_the_place_goes_to_the_right_and_the_other_comes_from_the_left_and_right_to_left_mirrors_both(data) {
        view.LayoutMirroring.enabled = data.mirrored;
        changeHeld(1);
        turner().elapsed = 149.9;
        fuzzyCompare(shiftOf(groupAt("farben")), -data.way, 0.5);
        turner().elapsed = 150;
        compare(shiftOf(groupAt("suche")), data.way);
        turner().finish();
        view.goBack();
        turner().paused = true;
        turner().elapsed = 149.9;
        fuzzyCompare(shiftOf(groupAt("suche")), data.way, 0.5);
        turner().elapsed = 150;
        compare(shiftOf(groupAt("farben")), -data.way);
    }

    function test_back_amid_a_place_change_goes_on_from_where_the_groups_stand_data() {
        return [{ tag: "while the old place leaves", at: 75, group: "farben" }, { tag: "while the new one comes", at: 200, group: "suche" }];
    }

    function test_back_amid_a_place_change_goes_on_from_where_the_groups_stand(data) {
        changeHeld(1);
        turner().elapsed = 150 * Math.floor(data.at / 150);
        turner().elapsed = data.at;
        const group = groupAt(data.group);
        const stood = [shiftOf(group), group.opacity];
        verify(Math.abs(stood[0]) > 1 && stood[1] > 0.1 && stood[1] < 0.99, `premise: ${stood}`);
        keyClick(Qt.Key_Escape);
        turner().paused = true;
        turner().elapsed = 0;
        compare([shiftOf(group), group.opacity], stood, "without a jump");
        turner().paused = false;
        tryVerify(() => !turner().running, 2000);
        verify(page(0).visible && !page(1).visible);
        compare([shiftOf(groupAt("farben")), groupAt("farben").opacity], [0, 1]);
    }

    function test_no_group_is_cut_beside_the_page_on_its_way_out_data() {
        return [{ tag: "forward, to the left", back: false }, { tag: "back, to the right", back: true }];
    }

    function test_no_group_is_cut_beside_the_page_on_its_way_out(data) {
        if (data.back) {
            pivot().select(1);
            turner().finish();
        }
        changeHeld(data.back ? 0 : 1);
        turner().elapsed = 149;
        const shown = data.back ? 1 : 0;
        const group = groupAt(data.back ? "angeheftet" : "farben");
        const scroller = findChild(page(shown), `scroll-${shown}`);
        const beside = group.mapToItem(page(shown), 0, 0).x;
        const at = group.mapToItem(scroller, 0, 0).x;
        verify(data.back ? beside + group.width > page(shown).width + 25 : beside < -25, `premise: it stands beside the page: ${beside}`);
        verify(at >= 0 && at + group.width <= scroller.width, `it stands within the box that clips it: ${at}`);
    }

    function test_a_scroller_beside_the_stage_ends_where_the_stage_begins_and_on_a_narrow_window_at_the_windows_edge() {
        const scroller = findChild(page(0), "scroll-0");
        const stage = findChild(view, "stage");
        const end = () => scroller.mapToItem(view, scroller.width, 0).x;
        verify(stage.beside, "premise: the stage stands beside the groups");
        compare(end(), stage.x);
        host.width = Tokens.bpSidewaysScrollMin - 1;
        verify(!stage.beside, "premise: the stage stands above the groups");
        compare(end(), view.width);
    }

    function test_a_press_beside_the_page_during_a_place_change_changes_no_setting() {
        host.width = 560;
        waitForRendering(view);
        const before = host.app.userText;
        changeHeld(1);
        turner().elapsed = 100;
        for (let y = page(0).y; y < view.height; y += 4)
            mouseClick(view, view.inset - 4, y);
        compare(host.app.userText, before);
    }

    function test_a_page_come_back_to_scrolled_down_starts_with_the_group_in_sight() {
        host.width = Tokens.bpSidewaysScrollMin - 1;
        host.height = 300;
        waitForRendering(view);
        const scroller = findChild(page(0), "scroll-0");
        scroller.contentY = scroller.contentHeight - scroller.height;
        verify(groupAt("farben").mapToItem(view, 0, groupAt("farben").height).y < 0, "premise: the first group is out of sight");
        Prefs.motion = "off";
        pivot().select(1);
        Prefs.motion = "on";
        changeHeld(0);
        turner().elapsed = 150;
        compare(turner().arrivingTurns[0].at, 150);
        verify(turner().arrivingTurns.every(turn => turn.part.item !== groupAt("farben")));
    }

    function test_choosing_a_later_place_turns_forward_and_an_earlier_one_back() {
        pivot().select(2);
        verify(!turner().back);
        tryVerify(() => page(2).visible);
        pivot().select(0);
        verify(turner().back);
        tryVerify(() => page(0).visible && !page(2).visible);
    }

    function test_under_reduced_motion_a_place_change_lands_at_once() {
        Prefs.motion = "off";
        pivot().select(2);
        verify(!turner().running);
        verify(page(2).visible);
        verify(!page(0).visible);
    }

    function test_the_keys_work_without_the_focus_being_set_by_hand() {
        keyClick(Qt.Key_Right);
        compare(pivot().currentIndex, 1);
    }

    function test_a_press_anywhere_in_the_window_takes_the_ring_and_tab_brings_it_back() {
        const rings = item => (item instanceof FocusRing && item.visible ? 1 : 0) + Array.from(item.children).reduce((sum, child) => sum + rings(child), 0);
        keyClick(Qt.Key_Tab);
        compare(rings(view), 1);
        mouseClick(view, 2, view.height - 2);
        compare(rings(view), 0);
        keyClick(Qt.Key_Tab);
        compare(rings(view), 1);
    }

    function test_escape_goes_back_one_place_with_the_back_turn_in_the_order_visited() {
        pivot().select(2);
        pivot().select(1);
        tryVerify(() => page(1).visible);
        keyClick(Qt.Key_Escape);
        compare(pivot().currentIndex, 2);
        verify(turner().back);
        tryVerify(() => page(2).visible && !page(1).visible);
        keyClick(Qt.Key_Escape);
        compare(pivot().currentIndex, 0);
        tryVerify(() => page(0).visible && !page(2).visible);
    }

    function test_escape_closes_a_list_opened_by_the_pointer_before_it_goes_back() {
        pivot().select(1);
        tryVerify(() => page(1).visible);
        const select = control("searchEscape");
        waitForRendering(select);
        mouseClick(findChild(select, "box"));
        verify(select.expanded);
        verify(!select.activeFocus, "a press gives no focus");
        keyClick(Qt.Key_Escape);
        verify(!select.expanded);
        compare(pivot().currentIndex, 1);
        keyClick(Qt.Key_Escape);
        compare(pivot().currentIndex, 0);
    }

    function test_alt_left_and_the_back_key_go_back_too() {
        pivot().select(2);
        keyClick(Qt.Key_Left, Qt.AltModifier);
        compare(pivot().currentIndex, 0);
        pivot().select(1);
        keyClick(Qt.Key_Back);
        compare(pivot().currentIndex, 0);
    }

    function test_the_mouse_back_button_goes_back() {
        pivot().select(1);
        mouseClick(view, 400, 400, Qt.BackButton);
        compare(pivot().currentIndex, 0);
    }

    function test_a_finger_tap_does_not_go_back() {
        pivot().select(1);
        const touch = touchEvent(view);
        touch.press(0, view, view.width - 50, 50).commit();
        touch.release(0, view, view.width - 50, 50).commit();
        compare(pivot().currentIndex, 1);
    }

    function test_back_at_the_top_place_does_nothing_and_does_not_close() {
        keyClick(Qt.Key_Escape);
        keyClick(Qt.Key_Left, Qt.AltModifier);
        compare(pivot().currentIndex, 0);
        compare(closeSpy.count, 0);
    }

    function test_the_arrow_keys_and_home_and_end_move_between_places() {
        keyClick(Qt.Key_Right);
        compare(pivot().currentIndex, 1);
        keyClick(Qt.Key_End);
        compare(pivot().currentIndex, 4);
        keyClick(Qt.Key_Left);
        compare(pivot().currentIndex, 3);
        keyClick(Qt.Key_Home);
        compare(pivot().currentIndex, 0);
    }

    function test_a_group_without_fields_says_that_they_are_still_to_come() {
        const group = groupAt("problem melden");
        verify(group);
        compare(group.children[1].item.text, "Kommt noch.");
    }

    function test_groups_stand_under_each_other_on_a_wide_window_too_beside_the_stage() {
        compare(view.columns, 2);
        tryVerify(() => groupAt("hintergrund").x === 0 && groupAt("hintergrund").y === groupAt("farben").height);
        compare(groupAt("hintergrund").width, page(0).width);
        verify(findChild(view, "stage").x > page(0).x + page(0).width);
    }

    function test_groups_stand_in_one_column_on_a_narrow_window() {
        view.parent.width = Tokens.bpSidewaysScrollMin - 1;
        compare(view.columns, 1);
        tryVerify(() => groupAt("hintergrund").x === 0 && groupAt("hintergrund").y > groupAt("farben").y);
    }

    function test_a_group_stands_space_xl_from_its_top_and_bottom_and_its_title_space_l_from_its_fields() {
        const group = groupAt("farben");
        const heading = group.children[0];
        compare(group.topPadding, Tokens.spaceXl);
        compare(group.bottomPadding, Tokens.spaceXl);
        compare(heading.y, Tokens.spaceXl);
        compare(group.children[1].y - (heading.y + heading.height), Tokens.spaceL);
        compare(group.height, group.children[1].y + group.children[1].height + Tokens.spaceXl);
    }

    function test_the_page_starts_at_its_first_group() {
        compare(findChild(view, "scroll-0").topMargin, 0);
        compare(findChild(view, "scroll-0").bottomMargin, 0);
        compare(groupAt("farben").y, 0);
    }

    function test_sideways_the_controls_take_half_the_room_up_to_two_and_a_half_tile_units_and_a_third_of_a_wide_window_data() {
        return [
            { width: 900, share: room => room / 2 },
            { width: 1200, share: () => 2.5 * Tokens.tileUnit },
            { width: 1800, share: room => room / 3 }
        ].map(row => Object.assign(row, { tag: `${row.width} px` }));
    }

    function test_sideways_the_controls_take_half_the_room_up_to_two_and_a_half_tile_units_and_a_third_of_a_wide_window(data) {
        view.parent.width = data.width;
        compare(page(0).width, data.share(data.width - 3 * Tokens.spaceXl));
        compare(findChild(view, "stage").x, page(0).x + page(0).width + Tokens.spaceXl);
    }

    // The switches in sight below `item`, however a page nests them.
    function switchesIn(item: Item): var {
        if (!item.visible)
            return [];
        if (item.onWord !== undefined)
            return [item];
        return Array.from(item.children).reduce((found, child) => found.concat(switchesIn(child)), []);
    }

    function test_every_switch_row_ends_with_its_word_at_the_columns_right_edge_at_every_place_data() {
        return [{ tag: "wide", width: 1000 }, { tag: "narrow", width: 500 }];
    }

    function test_every_switch_row_ends_with_its_word_at_the_columns_right_edge_at_every_place(data) {
        view.parent.width = data.width;
        const perPlace = [2, 1, 0, 1, 1];
        for (let place = 0; place < view.places.length; place++) {
            pivot().select(place);
            tryVerify(() => page(place).visible && !turner().running);
            tryVerify(() => switchesIn(page(place)).length === perPlace[place], 5000, `switches at place ${place}`);
            for (const each of switchesIn(page(place))) {
                const word = findChild(each, "word");
                const end = () => word.mapToItem(page(place), word.width, 0).x;
                tryVerify(() => Math.abs(end() - page(place).width) < 0.5, 1000, `${each.objectName} ends at the edge`);
            }
        }
    }

    // The controls of a page stand flush with its edges, so a ring standing outside them needs the page's scroller to reach past.
    function test_every_focus_ring_on_a_page_is_whole_at_its_leading_and_trailing_edges_data() {
        return [
            {
                tag: "aussehen, sideways",
                place: 0,
                width: 1000
            },
            {
                tag: "start, sideways",
                place: 1,
                width: 1000
            },
            {
                tag: "fenster, sideways",
                place: 3,
                width: 1000
            },
            {
                tag: "aussehen, stacked",
                place: 0,
                width: 500
            },
            {
                tag: "start, stacked",
                place: 1,
                width: 500
            },
            {
                tag: "fenster, stacked",
                place: 3,
                width: 500
            }
        ];
    }

    function test_every_focus_ring_on_a_page_is_whole_at_its_leading_and_trailing_edges(data) {
        view.parent.width = data.width;
        pivot().select(data.place);
        tryVerify(() => page(data.place).visible && !turner().running);
        pivot().forceActiveFocus();
        for (let tab = 0; tab < 30; tab++) {
            keyClick(Qt.Key_Tab);
            let host = view.Window.activeFocusItem;
            while (host && RingCut.rings(host).length === 0)
                host = host.parent;
            verify(host, `a ring shows at tab ${tab}`);
            const cutBy = RingCut.cut(host);
            verify(cutBy.left <= 1 && cutBy.right <= 1, `${data.tag}, tab ${tab}: left ${cutBy.left}, right ${cutBy.right}`);
        }
    }

    function ringHost(): var {
        let host = view.Window.activeFocusItem;
        while (host && RingCut.rings(host).length === 0)
            host = host.parent;
        return host;
    }

    function ringIsWholeVertically(tag: string) {
        const host = ringHost();
        verify(host, `${tag}: a ring shows`);
        const cutBy = RingCut.cut(host);
        verify(cutBy.top <= 1 && cutBy.bottom <= 1, `${tag}: top ${cutBy.top}, bottom ${cutBy.bottom}`);
    }

    // A short window, so that most of a page lies beyond the view and a focus must scroll it in.
    function test_tab_and_shift_tab_scroll_the_focus_with_its_ring_into_the_view_data() {
        return [
            {
                tag: "aussehen, sideways",
                place: 0,
                width: 1000
            },
            {
                tag: "start, sideways",
                place: 1,
                width: 1000
            },
            {
                tag: "fenster, sideways",
                place: 3,
                width: 1000
            },
            {
                tag: "aussehen, stacked",
                place: 0,
                width: 500
            },
            {
                tag: "start, stacked",
                place: 1,
                width: 500
            },
            {
                tag: "fenster, stacked",
                place: 3,
                width: 500
            }
        ];
    }

    function test_tab_and_shift_tab_scroll_the_focus_with_its_ring_into_the_view(data) {
        view.parent.width = data.width;
        view.parent.height = 260;
        pivot().select(data.place);
        tryVerify(() => page(data.place).visible && !turner().running);
        // The pivot takes its height from the new size a frame later, which moves the scroller under a ring revealed before.
        waitForRendering(view);
        pivot().forceActiveFocus();
        let scrolled = false;
        for (let tab = 0; tab < 30; tab++) {
            keyClick(Qt.Key_Tab);
            ringIsWholeVertically(`${data.tag}, tab ${tab}`);
            scrolled = scrolled || findChild(view, `scroll-${data.place}`).contentY > 0;
        }
        verify(scrolled, "the page scrolled");
        for (let back = 0; back < 30; back++) {
            keyClick(Qt.Key_Tab, Qt.ShiftModifier);
            ringIsWholeVertically(`${data.tag}, shift-tab ${back}`);
        }
    }

    Component {
        id: otherWindow

        Window {
            width: 100
            height: 100
            visible: true
        }
    }

    SignalSpy {
        id: focusSpy

        signalName: "activeFocusItemChanged"
    }

    // A browser hands the focus back when its window comes back and scrolls nothing.
    function test_coming_back_to_the_window_leaves_the_page_where_it_was_scrolled() {
        view.parent.width = 500;
        view.parent.height = 260;
        pivot().select(1);
        tryVerify(() => page(1).visible && !turner().running);
        pivot().forceActiveFocus();
        keyClick(Qt.Key_Tab);
        const focused = view.Window.activeFocusItem;
        verify(focused !== pivot(), "a control in the page has the focus");
        const scroll = findChild(view, "scroll-1");
        scroll.contentY = scroll.contentHeight - scroll.height;
        const scrolled = scroll.contentY;
        verify(scrolled > 0, "the page scrolls");
        const other = createTemporaryObject(otherWindow, testCase);
        other.requestActivate();
        tryVerify(() => other.active, 5000, "the other window is active");
        focusSpy.target = view.Window.window;
        focusSpy.clear();
        view.Window.window.requestActivate();
        tryVerify(() => focusSpy.count > 0 && view.Window.activeFocusItem === focused, 5000, "the window hands the focus back");
        compare(scroll.contentY, scrolled);
    }

    function test_a_control_scrolled_in_stands_the_rings_reach_from_the_edge_it_came_in_at_data() {
        return test_tab_and_shift_tab_scroll_the_focus_with_its_ring_into_the_view_data();
    }

    // scroll-padding-block: the ring's reach (rekta.css:1715), and no more scroll than that needs.
    function test_a_control_scrolled_in_stands_the_rings_reach_from_the_edge_it_came_in_at(data) {
        Prefs.motion = "off";
        view.parent.width = data.width;
        view.parent.height = 260;
        pivot().select(data.place);
        tryVerify(() => page(data.place).visible && !turner().running);
        pivot().forceActiveFocus();
        const scroll = findChild(view, `scroll-${data.place}`);
        let downs = 0;
        let ups = 0;
        waitForRendering(view);
        for (let step = 0; step < 60; step++) {
            const before = scroll.contentY;
            keyClick(Qt.Key_Tab, step < 30 ? Qt.NoModifier : Qt.ShiftModifier);
            const focused = view.Window.activeFocusItem;
            if (focused === pivot())
                continue;
            const top = focused.mapToItem(scroll.contentItem, 0, 0).y;
            if (scroll.contentY > before) {
                downs++;
                fuzzyCompare(scroll.contentY + scroll.height, top + focused.height + Geometry.focusRingReach, 0.5, `step ${step}, down`);
            } else if (scroll.contentY < before) {
                ups++;
                fuzzyCompare(scroll.contentY, top - Geometry.focusRingReach, 0.5, `step ${step}, up`);
            }
        }
        verify(downs > 0 && ups > 0, `scrolled down ${downs} and up ${ups} times`);
    }

    function test_sideways_the_pivot_the_pages_and_the_stage_stand_space_xl_in() {
        compare(pivot().x, Tokens.spaceXl);
        compare(pivot().width, view.width - 2 * Tokens.spaceXl);
        compare(page(0).x, Tokens.spaceXl);
        const stage = findChild(view, "stage");
        compare(stage.x + stage.width, view.width - Tokens.spaceXl);
    }

    function test_stacked_the_pivot_and_the_pages_stand_space_m_in() {
        view.parent.width = Tokens.bpSidewaysScrollMin - 1;
        tryVerify(() => view.columns === 1);
        compare(pivot().x, Tokens.spaceM);
        compare(pivot().width, view.width - 2 * Tokens.spaceM);
        compare(page(0).x, Tokens.spaceM);
        compare(page(0).width, view.width - 2 * Tokens.spaceM);
    }

    function test_sideways_the_pivot_has_no_line_below_it_and_the_pages_start_under_it() {
        compare(findChild(view, "underPivot"), null);
        compare(page(0).y, pivot().y + pivot().height);
    }

    function test_stacked_the_pivot_has_no_line_below_it_either_and_the_pages_start_under_the_stage() {
        view.parent.width = Tokens.bpSidewaysScrollMin - 1;
        tryVerify(() => view.columns === 1);
        compare(findChild(view, "underPivot"), null);
        const stage = findChild(view, "stage");
        compare(stage.y, pivot().y + pivot().height + Tokens.spaceS);
        compare(page(0).y, stage.y + stage.height);
    }

    function test_a_group_has_no_line_and_stands_space_xl_below_the_one_before_it_data() {
        return [
            { tag: "sideways", width: 900 },
            { tag: "stacked", width: Tokens.bpSidewaysScrollMin - 1 }
        ];
    }

    function test_a_group_has_no_line_and_stands_space_xl_below_the_one_before_it(data) {
        view.parent.width = data.width;
        tryVerify(() => groupAt("hintergrund").y > groupAt("farben").y);
        compare(findChild(view, "hairline-hintergrund"), null);
        compare(groupAt("farben").topPadding, Tokens.spaceXl, "the first keeps its space above");
        compare(groupAt("hintergrund").topPadding, 0, "the next one takes the space of the one before it");
        compare(groupAt("farben").bottomPadding, Tokens.spaceXl);
    }

    function test_stacked_groups_follow_each_other_with_the_space_of_their_own_padding_only() {
        view.parent.width = Tokens.bpSidewaysScrollMin - 1;
        tryVerify(() => groupAt("hintergrund").y > groupAt("farben").y);
        compare(groupAt("hintergrund").y, groupAt("farben").y + groupAt("farben").height);
    }

    function test_the_minimum_width_leaves_room_for_two_columns_of_two_tile_units() {
        const columnWidth = (view.minimumWidth - 2 * Tokens.spaceXl - Tokens.spaceXl) / 2;
        verify(columnWidth >= 2 * Tokens.tileUnit);
        verify(view.minimumWidth >= Tokens.bpSidewaysScrollMin);
        verify(view.minimumHeight > Tokens.bpShortHeight);
    }

    function test_ctrl_w_asks_to_close_and_escape_does_not() {
        pivot().select(1);
        keyClick(Qt.Key_Escape);
        compare(closeSpy.count, 0);
        keyClick(Qt.Key_W, Qt.ControlModifier);
        compare(closeSpy.count, 1);
    }

    function test_a_plain_w_does_not_close() {
        keyClick(Qt.Key_W);
        compare(closeSpy.count, 0);
    }

    function control(name: string): var {
        return findChild(view, name);
    }

    function optionsOf(segments: var): var {
        return Array.from(findChild(segments, "options").children).filter(child => child.modelData !== undefined);
    }

    // The field a control stands in.
    function settingOf(item: var): var {
        let at = item;
        while (at && at.about === undefined)
            at = at.parent;
        return at;
    }

    // What a screen reader hears of the control besides its name, as the stage shows it.
    function hintOf(name: string): string {
        return view.words.spoken(settingOf(control(name)).about);
    }

    function written(): var {
        return JSON.parse(host.app.userText);
    }

    function test_the_start_place_offers_escape_as_a_select_and_no_tempo() {
        pivot().select(1);
        compare(control("startTempo"), null);
        compare(control("searchEscape").currentText, "leert die suche und schließt den start");
    }

    function test_the_aussehen_place_offers_the_ground_as_einfarbig_kachelmuster_himmel_and_eigenes_bild_in_muster_und_bild_einfarbig_by_default() {
        view.parent.width = 1000;
        waitForRendering(view);
        const segments = control("background");
        compare(segments.options.join(" "), "einfarbig kachelmuster himmel eigenes bild");
        compare(segments.currentIndex, 0);
        compare(findChild(settingOf(segments), "label").text, "muster und bild");
        verify(isInside(segments, groupAt("hintergrund")));
        compare(Array.from(segments.disabledOptions), [3], "sky's picture is there and Qt reads it; no own picture is chosen yet");
        compare(findChild(segments, "why").text, "noch kein bild gewählt", "and says why; the button below chooses one");
        verify(findChild(segments, "options").width <= segments.width, "the four fit on one line");
    }

    function test_the_aussehen_place_offers_the_density_as_abstaende_and_writes_the_chosen_one() {
        const segments = control("density");
        verify(isInside(segments, groupAt("abstände")));
        compare(segments.options.join(" "), "automatisch bequem kompakt");
        compare(segments.label, "abstände");
        verify(hintOf("density").includes("zurzeit kompakt"));
        compare(segments.currentIndex, 0, "automatic by default");
        segments.choose(2);
        compare(written().density, "compact");
        compare(segments.currentIndex, 2);
        host.app.userText = '{"version":1,"density":"comfortable"}';
        compare(segments.currentIndex, 1, "a change to the file shows");
    }

    function test_an_old_wide_size_of_the_gone_anzeige_tile_stays_in_the_file_and_breaks_nothing() {
        host.app.userText = '{"version":1,"panelWide":["display"]}';
        compare(sizeSelect("session").currentText, "klein");
        sizeSelect("session").choose(1);
        compare(written().panelWide, ["display", "session"]);
    }

    function test_the_aussehen_place_offers_the_theme_as_hell_dunkel_daemmerung_and_schwarz_in_farben_above_more_contrast() {
        const segments = control("theme");
        compare(segments.options.join(" "), "hell dunkel dämmerung schwarz");
        verify(!hintOf("theme").includes("#"), "no colour codes in the words");
        verify(findChild(segments, "options").width <= segments.parent.width, "the four fit on one line");
        verify(isInside(segments, groupAt("farben")));
        verify(settingOf(segments).y + settingOf(segments).height < settingOf(control("contrast")).y);
    }

    function test_the_theme_never_reaches_past_its_column_at_the_minimum_width_in_either_density() {
        for (const density of ["compact", "comfortable"]) {
            Prefs.density = density;
            view.parent.width = view.minimumWidth;
            tryCompare(Tokens, "density", density);
            waitForRendering(view);
            const shown = [control("theme"), control("themeSelect")].find(item => item.visible);
            verify(shown, `${density}: one control shows`);
            const width = shown === control("theme") ? findChild(shown, "options").width : shown.width;
            verify(width <= shown.parent.width, `${density}: ${width} within ${shown.parent.width}`);
        }
        Prefs.density = "auto";
    }

    function test_the_ground_never_reaches_past_its_column_at_the_minimum_width_in_either_density() {
        for (const density of ["compact", "comfortable"]) {
            Prefs.density = density;
            view.parent.width = view.minimumWidth;
            tryCompare(Tokens, "density", density);
            waitForRendering(view);
            const shown = [control("background"), control("backgroundSelect")].find(item => item.visible);
            verify(shown, `${density}: one control shows`);
            const width = shown === control("background") ? shown.optionsWidth : shown.width;
            verify(width <= shown.parent.width, `${density}: ${width} within ${shown.parent.width}`);
        }
    }

    function test_the_ground_select_that_replaces_the_segments_greys_what_cannot_be_chosen_with_why_and_writes_the_ground() {
        Prefs.density = "comfortable";
        view.parent.width = view.minimumWidth;
        const select = control("backgroundSelect");
        tryCompare(select, "visible", true);
        verify(!control("background").visible);
        compare(select.options.map(option => option.text).join(" "), "einfarbig kachelmuster himmel eigenes bild");
        compare(select.options[3].disabledReason, "noch kein bild gewählt");
        compare(select.Accessible.name, "muster und bild einfarbig");
        const label = findChild(settingOf(select), "label");
        compare(label.text, "muster und bild");
        verify(!label.truncated && label.lineCount === 1 && label.implicitWidth <= label.width, "whole at the narrowest window");
        select.forceActiveFocus();
        keyClick(Qt.Key_End);
        compare(written().background, "sky", "the keys stop before the own picture");
        keyClick(Qt.Key_Down);
        compare(written().background, "sky");
        verify(view.settings.set("backgroundPicture", "/srv/pictures/lake.jpg"));
        tryVerify(() => select.options[3].disabledReason === "eigenes bild fehlt");
        verify(files.writePicture("calm.png", 16, 9, "#808080", []));
        view.choosePicture(`file://${files.path("calm.png")}`);
        compare(select.currentIndex, 3);
        tryVerify(() => select.options[3].disabledReason === "");
        select.choose(0);
        compare(written().background, "solid");
        keyClick(Qt.Key_End);
        compare(written().background, "picture", "a picture that can be shown can be chosen again");
    }

    function test_the_ground_hands_its_focus_over_when_segments_and_select_trade_places() {
        // Wide enough for the compact segments, too narrow for the comfortable ones.
        view.parent.width = 960;
        waitForRendering(view);
        verify(control("background").visible, "compact: the segments fit");
        control("background").forceActiveFocus();
        Prefs.density = "comfortable";
        tryCompare(control("backgroundSelect"), "visible", true);
        compare(view.Window.activeFocusItem, control("backgroundSelect"), "the focus moves to the select");
        keyClick(Qt.Key_Down);
        compare(written().background, "rekta", "the keys act on the control in sight");
        Prefs.density = "compact";
        tryCompare(control("background"), "visible", true);
        compare(view.Window.activeFocusItem, control("background"), "and back to the segments");
    }

    function test_the_theme_select_that_replaces_the_segments_writes_the_theme() {
        Prefs.density = "comfortable";
        view.parent.width = view.minimumWidth;
        tryCompare(control("themeSelect"), "visible", true);
        control("themeSelect").choose(2);
        compare(written().theme, "dusk");
        compare(control("themeSelect").currentIndex, 2);
        Prefs.density = "auto";
    }

    function test_the_theme_shows_the_step_the_system_and_the_ground_make() {
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        compare(control("theme").currentIndex, 0, "a light system");
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(control("theme").currentIndex, 1, "a dark system");
        host.app.userText = '{"version":1,"ground":"black"}';
        compare(control("theme").currentIndex, 3, "black over a dark system");
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        compare(control("theme").currentIndex, 0, "black waits under a light system: the ground applies only while dark");
    }

    function test_the_theme_follows_a_scheme_change_from_outside_live() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(control("theme").currentIndex, 1);
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        compare(control("theme").currentIndex, 0);
        compare(host.runs.length, 0, "a change from outside runs nothing");
    }

    function test_choosing_dunkel_on_a_light_system_asks_plasma_for_the_dark_theme_and_writes_the_normal_ground() {
        host.kdeglobals = "[KDE]\nDefaultDarkLookAndFeel=org.example.dark-night\nDefaultLightLookAndFeel=org.example.light-day\n";
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        control("theme").choose(1);
        compare(host.runs.length, 1);
        compare(host.runs[0], ["plasma-apply-lookandfeel", "--apply", "org.example.dark-night"]);
        compare(written().ground, "normal");
        compare(Tokens.theme, "dark", "the shell follows the system");
        compare(control("theme").currentIndex, 1);
    }

    function test_choosing_the_step_the_system_already_has_runs_nothing() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        control("theme").choose(3);
        compare(host.runs.length, 0);
        compare(written().ground, "black");
        control("theme").choose(1);
        compare(host.runs.length, 0);
        compare(written().ground, "normal");
    }

    function test_choosing_schwarz_on_a_light_system_asks_for_dark_and_writes_the_black_ground() {
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        control("theme").choose(3);
        compare(host.runs.length, 1);
        compare(host.runs[0][2], "org.kde.breezedark.desktop");
        compare(written().ground, "black");
        verify(Prefs.black);
        compare(Tokens.color, Tokens.black);
        compare(control("theme").currentIndex, 3);
    }

    function test_choosing_hell_asks_for_the_light_theme_and_turns_the_black_ground_off() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        control("theme").choose(3);
        control("theme").choose(0);
        compare(host.runs.length, 1);
        compare(host.runs[0][2], "org.kde.breeze.desktop");
        compare(written().ground, "normal");
        verify(!Prefs.black);
        compare(Tokens.color, Tokens.light);
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(Tokens.color, Tokens.dark, "the ground stays off when dark returns");
    }

    function test_the_chosen_step_stands_while_plasma_has_not_yet_switched() {
        host.daemon = false;
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        control("theme").choose(1);
        compare(control("theme").currentIndex, 1, "no snap back while the switch is on its way");
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(control("theme").currentIndex, 1);
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        compare(control("theme").currentIndex, 0, "once Plasma has switched the system decides again");
    }

    function test_a_change_of_mind_before_plasma_has_switched_is_sent_too() {
        host.daemon = false;
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        control("theme").choose(1);
        control("theme").choose(0);
        compare(host.runs.length, 2);
        compare(host.runs[1][2], "org.kde.breeze.desktop");
        compare(control("theme").currentIndex, 0);
    }

    function test_when_plasma_does_not_switch_the_step_goes_back_to_the_systems_after_the_wait() {
        host.daemon = false;
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        control("theme").choose(1);
        compare(control("theme").currentIndex, 1);
        tryCompare(control("theme"), "currentIndex", 0, 6000);
    }

    function test_the_panels_dunkel_and_the_segments_are_one_setting_and_black_survives_the_round_trip() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        control("theme").choose(3);
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        compare(control("theme").currentIndex, 0, "dark to light shows hell");
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        compare(control("theme").currentIndex, 3, "back to dark shows the kept black ground, only while dark and black");
        compare(Tokens.color, Tokens.black);
        compare(host.runs.length, 0, "the panel is the one that switched, the segments ran nothing");
    }

    function test_hell_dunkel_and_schwarz_each_write_the_theme_system() {
        for (const step of [3, 0, 1]) {
            host.app.userText = '{"version":1,"theme":"dusk"}';
            control("theme").choose(step);
            compare(written().theme, "system", control("theme").options[step]);
            compare(Prefs.theme, "system", "the shell follows");
        }
    }

    function test_choosing_daemmerung_after_schwarz_keeps_the_black_ground_and_takes_the_dusk_black_colours() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        control("theme").choose(3);
        compare(Tokens.color, Tokens.black);
        control("theme").choose(2);
        compare(written().ground, "black");
        compare(written().theme, "dusk");
        compare(Tokens.color, Tokens.duskBlack);
    }

    function test_choosing_daemmerung_writes_the_theme_dusk_and_leaves_plasmas_scheme_and_the_ground() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        host.app.userText = '{"version":1,"ground":"black"}';
        control("theme").choose(2);
        compare(written().theme, "dusk");
        compare(written().ground, "black");
        compare(host.runs.length, 0, "Plasma's scheme stays");
        compare(control("theme").currentIndex, 2);
        compare(Prefs.theme, "dusk", "the shell and the app follow at once");
        compare(Tokens.color, Tokens.duskBlack);
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        compare(control("theme").currentIndex, 2, "dämmerung stays chosen under either scheme");
        compare(Tokens.color, Tokens.duskLight);
    }

    function test_from_daemmerung_dunkel_asks_plasma_for_the_dark_scheme_only_where_it_is_light() {
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        control("theme").choose(2);
        control("theme").choose(1);
        compare(host.runs.length, 1);
        compare(host.runs[0][2], "org.kde.breezedark.desktop");
        compare(control("theme").currentIndex, 1);
        compare(Tokens.color, Tokens.dark);
        control("theme").choose(2);
        control("theme").choose(1);
        compare(host.runs.length, 1, "Plasma is dark already");
    }

    function test_from_daemmerung_hell_asks_plasma_for_the_light_scheme_only_where_it_is_dark() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        control("theme").choose(2);
        control("theme").choose(0);
        compare(host.runs.length, 1);
        compare(host.runs[0][2], "org.kde.breeze.desktop");
        compare(control("theme").currentIndex, 0);
        compare(Tokens.color, Tokens.light);
        control("theme").choose(2);
        control("theme").choose(0);
        compare(host.runs.length, 1, "Plasma is light already");
    }

    function test_a_change_of_mind_through_daemmerung_before_plasma_has_switched_is_sent_too() {
        host.daemon = false;
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        control("theme").choose(1);
        control("theme").choose(2);
        compare(control("theme").currentIndex, 2, "dämmerung shows while the switch is on its way");
        control("theme").choose(0);
        compare(host.runs.length, 2);
        compare(host.runs[1][2], "org.kde.breeze.desktop");
        compare(control("theme").currentIndex, 0);
    }

    function test_with_dusk_set_in_nix_daemmerung_is_chosen_and_the_hint_names_that_default() {
        host.app.defaultsText = '{"theme":"dusk"}';
        compare(control("theme").currentIndex, 2);
        verify(!hintOf("theme").includes("Vorgabe"));
        control("theme").choose(1);
        verify(hintOf("theme").endsWith("Vorgabe: dämmerung."));
        host.app.defaultsText = "";
        host.app.userText = '{"version":1,"theme":"dusk"}';
        verify(hintOf("theme").endsWith("Vorgabe: nicht dämmerung."));
    }

    function test_choosing_sky_picks_daemmerung_once_and_the_theme_stays_free_and_survives_another_ground() {
        control("background").choose(2);
        verify(hintOf("background").includes("Er bringt das Thema Dämmerung mit."));
        compare(written().background, "sky");
        compare(written().theme, "dusk");
        compare(control("theme").currentIndex, 2);
        compare(Prefs.theme, "dusk");
        control("theme").choose(0);
        compare(written().theme, "system");
        compare(written().background, "sky", "sky stays");
        compare(control("theme").currentIndex, 0);
        compare(Tokens.color, Tokens.light);
        control("background").choose(0);
        compare(written().theme, "system", "another ground leaves the theme");
        control("theme").choose(2);
        control("background").choose(1);
        compare(written().theme, "dusk", "another ground keeps dusk too");
    }

    function test_choosing_sky_picks_daemmerung_also_where_another_theme_was_chosen_before() {
        host.app.userText = '{"version":1,"background":"solid","theme":"system"}';
        compare(control("theme").currentIndex, 0);
        control("background").choose(2);
        compare(written().theme, "dusk");
        compare(control("theme").currentIndex, 2);
        compare(Prefs.theme, "dusk");
    }

    function test_more_contrast_in_the_app_under_schwarz_takes_the_black_contrast_colours() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        control("theme").choose(3);
        control("contrast").activate();
        compare(written().contrast, "more");
        compare(Tokens.color, Tokens.blackContrast);
    }

    function test_with_schwarz_set_in_nix_the_theme_shows_it_and_the_hint_names_that_default() {
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        host.app.defaultsText = '{"ground":"black"}';
        compare(control("theme").currentIndex, 3);
        verify(!hintOf("theme").includes("Vorgabe"));
        control("theme").choose(1);
        verify(hintOf("theme").endsWith("Vorgabe: schwarz."));
        host.app.defaultsText = "";
        host.app.userText = '{"version":1,"ground":"black"}';
        verify(hintOf("theme").endsWith("Vorgabe: nicht schwarz."));
    }

    function test_the_aussehen_place_offers_more_contrast_in_farben_off_by_default() {
        const toggle = control("contrast");
        compare(toggle.label, "mehr kontrast");
        verify(!toggle.checked);
        verify(isInside(toggle, groupAt("farben")));
    }

    function isInside(item: var, ancestor: var): bool {
        for (let p = item; p; p = p.parent) {
            if (p === ancestor)
                return true;
        }
        return false;
    }

    function test_more_contrast_writes_more_then_normal_and_the_shell_follows_at_once() {
        control("contrast").activate();
        compare(written().contrast, "more");
        verify(Prefs.moreContrast);
        verify(Tokens.moreContrast);
        verify(control("contrast").checked);
        control("contrast").activate();
        compare(written().contrast, "normal");
        verify(!Tokens.moreContrast);
        verify(!control("contrast").checked);
    }

    function test_more_contrast_shows_on_while_the_system_asks_for_it_and_off_writes_normal() {
        Prefs.systemMoreContrast = true;
        verify(control("contrast").checked, "system is the default and follows the system");
        verify(Tokens.moreContrast);
        control("contrast").activate();
        compare(written().contrast, "normal");
        verify(!Tokens.moreContrast, "normal wins over the system");
    }

    function test_with_more_contrast_set_in_nix_the_toggle_is_on_and_the_hint_names_that_default() {
        host.app.defaultsText = '{"contrast":"more"}';
        verify(control("contrast").checked);
        verify(!hintOf("contrast").includes("Vorgabe"));
        host.app.userText = '{"version":1,"contrast":"normal"}';
        verify(!control("contrast").checked);
        verify(hintOf("contrast").endsWith("Vorgabe: an."));
        host.app.defaultsText = "";
        verify(hintOf("contrast").endsWith("Vorgabe: wie das system."));
    }

    function test_the_aussehen_place_offers_less_transparency_in_flaeche_below_the_ground_off_by_default() {
        const toggle = control("transparency");
        compare(toggle.label, "weniger transparenz");
        verify(!toggle.checked);
        verify(isInside(toggle, groupAt("hintergrund")));
        const ground = settingOf(control("background"));
        const button = control("choosePicture");
        const transparency = settingOf(toggle);
        verify(isInside(button, ground), "the button to choose a picture stands with the ground");
        compare(transparency.y - (ground.y + ground.height), Tokens.spaceM);
    }

    function test_less_transparency_writes_reduce_then_normal_and_the_shell_follows_at_once() {
        control("transparency").activate();
        compare(written().transparency, "reduce");
        verify(Tokens.reducedTransparency);
        verify(Qt.colorEqual(Tokens.color.glass, Tokens.color.bg));
        verify(control("transparency").checked);
        control("transparency").activate();
        compare(written().transparency, "normal");
        verify(!Tokens.reducedTransparency);
        verify(!Qt.colorEqual(Tokens.color.glass, Tokens.color.bg));
        verify(!control("transparency").checked);
    }

    function test_less_transparency_shows_on_while_the_system_asks_for_it_and_off_writes_normal() {
        Prefs.systemReducedTransparency = true;
        verify(control("transparency").checked, "system is the default and follows the system");
        verify(Tokens.reducedTransparency);
        control("transparency").activate();
        compare(written().transparency, "normal");
        verify(!Tokens.reducedTransparency, "normal wins over the system");
    }

    function test_with_less_transparency_set_in_nix_the_toggle_is_on_and_the_hint_names_that_default() {
        host.app.defaultsText = '{"transparency":"reduce"}';
        verify(control("transparency").checked);
        verify(!hintOf("transparency").includes("Vorgabe"));
        host.app.userText = '{"version":1,"transparency":"normal"}';
        verify(!control("transparency").checked);
        verify(hintOf("transparency").endsWith("Vorgabe: an."));
        host.app.defaultsText = "";
        verify(hintOf("transparency").endsWith("Vorgabe: wie das system."));
    }

    function test_choosing_what_escape_does_writes_it_and_the_shell_follows() {
        pivot().select(1);
        const select = control("searchEscape");
        select.forceActiveFocus();
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        verify(!select.expanded);
        compare(written().searchEscape, "back");
        compare(host.shell.value("searchEscape"), "back");
        compare(select.currentText, "leert die suche, zurück zum ort davor");
    }

    function test_each_ground_writes_the_background_and_the_shell_follows_at_once() {
        verify(host.backdrop.solid);
        control("background").choose(1);
        compare(written().background, "rekta");
        verify(!host.backdrop.solid && !host.backdrop.pictured);
        control("background").choose(2);
        compare(written().background, "sky");
        verify(host.backdrop.pictured);
        compare(host.backdrop.picture, view.sky.url);
        control("background").choose(0);
        compare(written().background, "solid");
        verify(host.backdrop.solid && !host.backdrop.pictured);
    }

    function test_the_ground_is_chosen_with_the_arrow_keys() {
        const segments = control("background");
        segments.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(written().background, "rekta");
        keyClick(Qt.Key_Right);
        compare(written().background, "sky");
        keyClick(Qt.Key_Home);
        compare(written().background, "solid");
        compare(segments.currentIndex, 0);
    }

    function test_without_its_picture_sky_is_grey_says_why_beside_the_choice_and_cannot_be_chosen() {
        view.parent.width = 1000;
        view.sky.path = "wallpapers/rekta-none/contents/images/1920x1080.webp";
        const segments = control("background");
        compare(Array.from(segments.disabledOptions), [2, 3], "sky, and the own picture still to be chosen");
        const why = findChild(segments, "why");
        verify(why.visible);
        compare(why.text, "bild für himmel fehlt; noch kein bild gewählt");
        verify(why.x + why.width <= segments.width, "the reason stays within the column");
        segments.forceActiveFocus();
        keyClick(Qt.Key_End);
        compare(written().background, "rekta", "the keys stop before it");
        mouseClick(optionsOf(segments)[2]);
        compare(written().background, "rekta", "a press does nothing");
        compare(host.backdrop.picture.toString(), "");
    }

    function test_sky_that_qt_cannot_read_is_grey_with_its_own_reason() {
        view.sky.path = "wallpapers/rekta-sky/metadata.json";
        verify(view.sky.found);
        const why = findChild(control("background"), "why");
        tryCompare(why, "text", "bild für himmel nicht lesbar; noch kein bild gewählt");
        compare(Array.from(control("background").disabledOptions), [2, 3]);
    }

    function test_sky_set_but_missing_stays_chosen_in_grey_and_the_shell_shows_bg() {
        host.app.userText = '{"version":1,"background":"sky"}';
        view.sky.path = "wallpapers/rekta-none/contents/images/1920x1080.webp";
        const segments = control("background");
        compare(segments.currentIndex, 2);
        compare(findChild(segments, "slide").color, Tokens.color.disabled);
        verify(host.backdrop.solid && !host.backdrop.pictured);
    }

    function test_the_accent_stands_right_under_the_ground_only_while_it_is_sky_rose_by_default() {
        const accent = control("skyAccent");
        const field = settingOf(accent);
        const ground = settingOf(control("background"));
        verify(!field.visible, "einfarbig brings no accent");
        control("background").choose(2);
        verify(field.visible);
        waitForItemPolished(field.parent);
        compare(findChild(field, "label").text, "akzent");
        compare(accent.options.join(" "), "rosé himmel");
        compare(accent.currentIndex, 0);
        compare(field.y - (ground.y + ground.height), Tokens.spaceM);
        verify(isInside(accent, groupAt("hintergrund")));
        control("background").choose(1);
        verify(!field.visible, "the echo brings none");
    }

    function test_choosing_an_accent_writes_it_and_the_shell_and_the_app_follow_at_once() {
        control("background").choose(2);
        verify(Qt.colorEqual(Tokens.color.accent, "#714d4b"), "rose");
        control("skyAccent").choose(1);
        compare(written().skyAccent, "himmel");
        compare(Prefs.accent, "himmel");
        verify(Qt.colorEqual(Tokens.color.accent, "#7b8892") && Qt.colorEqual(Tokens.color.textOnAccent, "#1f1a14"), "himmel");
        verify(Qt.colorEqual(Tokens.color.focus, "#7b8892"), "the focus ring is the accent");
        compare(control("skyAccent").currentIndex, 1);
        control("skyAccent").choose(0);
        compare(written().skyAccent, "rose");
        verify(Qt.colorEqual(Tokens.color.accent, "#714d4b"));
        control("background").choose(0);
        verify(Qt.colorEqual(Tokens.color.accent, Tokens.accents.ink.duskLight.accent), "einfarbig: ink, of dusk, which sky brought");
        compare(written().skyAccent, "rose", "the choice stays for the next time sky is chosen");
    }

    function test_the_accent_is_chosen_with_the_arrow_keys() {
        control("background").choose(2);
        const accent = control("skyAccent");
        accent.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(written().skyAccent, "himmel");
        keyClick(Qt.Key_Left);
        compare(written().skyAccent, "rose");
        keyClick(Qt.Key_End);
        compare(written().skyAccent, "himmel");
        compare(accent.currentIndex, 1);
    }

    function test_the_accent_follows_a_hand_edit_after_a_choice_made_here() {
        control("background").choose(2);
        control("skyAccent").choose(1);
        host.app.userText = '{"version":1,"background":"sky","skyAccent":"rose"}';
        compare(control("skyAccent").currentIndex, 0);
        host.app.userText = '{"version":1,"background":"sky","skyAccent":"something else"}';
        compare(control("skyAccent").currentIndex, 0, "an accent sky does not bring shows as rose, as the shell takes it");
    }

    function test_another_ground_set_in_the_file_hides_the_accent_and_hands_its_focus_to_the_ground() {
        view.parent.width = 1000;
        host.app.userText = '{"version":1,"background":"sky"}';
        control("skyAccent").forceActiveFocus();
        host.app.userText = '{"version":1,"background":"rekta"}';
        verify(!settingOf(control("skyAccent")).visible);
        compare(view.Window.activeFocusItem, control("background"));
    }

    function test_in_a_narrow_window_another_ground_set_in_the_file_hands_the_accents_focus_to_the_select() {
        Prefs.density = "comfortable";
        view.parent.width = view.minimumWidth;
        tryCompare(control("backgroundSelect"), "visible", true);
        host.app.userText = '{"version":1,"background":"sky"}';
        control("skyAccent").forceActiveFocus();
        host.app.userText = '{"version":1,"background":"rekta"}';
        compare(view.Window.activeFocusItem, control("backgroundSelect"));
    }

    function test_a_file_that_is_not_local_chosen_in_the_dialog_changes_nothing_and_says_nothing() {
        const before = host.app.userText;
        view.choosePicture("https://example.com/lake.jpg");
        compare(host.app.userText, before);
        compare(control("groundAdvice").text, "");
    }

    function test_with_himmel_set_in_nix_the_hint_names_that_default() {
        host.app.defaultsText = '{"background":"sky","skyAccent":"himmel"}';
        verify(settingOf(control("skyAccent")).visible, "sky from Nix brings the accent's choice");
        compare(control("skyAccent").currentIndex, 1);
        verify(!hintOf("skyAccent").includes("Vorgabe"));
        host.app.userText = '{"version":1,"skyAccent":"rose"}';
        compare(control("skyAccent").currentIndex, 0);
        verify(hintOf("skyAccent").endsWith("Vorgabe: himmel."));
    }

    function test_a_newer_file_locks_the_accent_too() {
        host.app.userText = '{"version":2,"background":"sky","skyAccent":"himmel"}';
        compare(control("skyAccent").currentIndex, 1, "it is still read");
        compare(control("skyAccent").disabledReason, "datei zu neu");
        control("skyAccent").choose(0);
        compare(host.app.userText, '{"version":2,"background":"sky","skyAccent":"himmel"}');
    }

    function test_the_start_place_offers_zuletzt_as_a_toggle_that_is_on_by_default_and_the_shell_follows_it() {
        pivot().select(1);
        verify(groupAt("zuletzt"));
        compare(control("showRecent").label, "im start zeigen", "the group already says zuletzt");
        compare(control("showRecent").Accessible.name, "zuletzt im start zeigen");
        verify(control("showRecent").checked);
        control("showRecent").activate();
        compare(written().showRecent, false);
        compare(host.shell.value("showRecent"), false);
        control("showRecent").activate();
        compare(written().showRecent, true);
    }

    function test_with_zuletzt_off_in_nix_the_hint_names_that_default() {
        host.app.defaultsText = '{"showRecent":false}';
        verify(!control("showRecent").checked);
        host.app.userText = '{"version":1,"showRecent":true}';
        verify(control("showRecent").checked);
        verify(hintOf("showRecent").endsWith("Vorgabe: aus."));
    }

    function test_the_session_place_offers_the_sounds_as_a_toggle_that_is_on_by_default_and_the_shell_follows_it() {
        pivot().select(4);
        verify(groupAt("klänge"));
        verify(control("sounds").checked);
        control("sounds").activate();
        compare(written().sounds, false);
        compare(host.shell.value("sounds"), false);
        control("sounds").activate();
        compare(written().sounds, true);
        host.app.defaultsText = '{"sounds":false}';
        verify(hintOf("sounds").endsWith("Vorgabe: aus."));
    }

    function test_a_value_that_differs_from_the_nix_default_names_the_default_in_the_hint() {
        host.app.defaultsText = '{"searchEscape":"back","background":"solid"}';
        compare(control("searchEscape").currentIndex, 1);
        verify(!hintOf("searchEscape").includes("Vorgabe"));
        host.app.userText = '{"version":1,"searchEscape":"close","background":"sky"}';
        verify(hintOf("searchEscape").endsWith("Vorgabe: leert die suche, zurück zum ort davor."));
        verify(hintOf("background").endsWith("Vorgabe: einfarbig."));
    }

    // The names of the shown nodes of one role at and under an item, as a screen reader finds them.
    function spoken(item: var, role: int): var {
        return AccessibleNodes.under(item).filter(node => node.role === role).map(node => node.name);
    }

    function turnTo(place: int) {
        pivot().select(place);
        tryVerify(() => page(place).visible && !turner().running);
    }

    function test_a_screen_reader_finds_each_group_heading_once() {
        const headings = [["farben", "hintergrund", "abstände"], ["suche", "angeheftet", "zuletzt"], ["kacheln"], ["anordnung"], ["klänge", "problem melden"]];
        for (let place = 0; place < headings.length; place++) {
            turnTo(place);
            compare(spoken(page(place), Accessible.Heading), headings[place]);
        }
    }

    function test_every_control_of_a_setting_tells_a_screen_reader_what_it_is_for() {
        const told = [["theme", "contrast", "background", "transparency", "density"], ["searchEscape", "app", "showRecent"], ["size"], ["tiling", "tilingWide", "tilingTall", "tilingGap"], ["sounds"]];
        for (let place = 0; place < told.length; place++) {
            turnTo(place);
            for (const name of told[place]) {
                const item = findChild(page(place), name);
                const heard = name === "app" ? item.description : item.Accessible.description;
                verify(heard.endsWith("."), `${name}: ${heard}`);
            }
        }
        ignoreWarning(/settings.json holds no JSON object/);
        host.app.userText = "{ not json";
        compare(control("theme").Accessible.description, "datei nicht lesbar. Heller Grund, dunkle Schrift.", "the cause comes first");
    }

    function test_a_page_shows_no_explanation_only_what_is_missing_or_to_come() {
        const shown = [[], [], [], [], ["Kommt noch."]];
        for (let place = 0; place < shown.length; place++) {
            turnTo(place);
            const sentences = spoken(page(place), Accessible.StaticText);
            compare(sentences.length, shown[place].length, sentences.join(" | "));
            shown[place].forEach((opening, index) => verify(sentences[index].startsWith(opening), sentences[index]));
        }
    }

    function kicker(): string {
        return findChild(view, "kicker").text;
    }

    function test_the_stage_explains_the_setting_the_focus_reaches() {
        const reached = [];
        pivot().forceActiveFocus();
        for (let tab = 0; tab < 6; tab++) {
            keyClick(Qt.Key_Tab);
            reached.push(kicker());
        }
        compare(reached, ["thema", "mehr kontrast", "muster und bild", "muster und bild", "weniger transparenz", "abstände"]);
    }

    function test_the_stage_explains_the_setting_under_a_pointer_that_moves_and_keeps_it_on_the_way_to_the_picture() {
        const contrast = control("contrast");
        mouseMove(contrast, 10, contrast.height / 2);
        compare(kicker(), "mehr kontrast");
        const stage = findChild(view, "stage");
        mouseMove(stage, stage.width / 2, 40);
        compare(kicker(), "mehr kontrast");
        mouseMove(settingOf(control("theme")), 4, 4);
        compare(kicker(), "thema", "its label counts too");
    }

    function test_a_page_scrolled_under_a_resting_pointer_leaves_the_words_to_the_focus() {
        host.height = 560;
        waitForRendering(view);
        const scroller = findChild(view, "scroll-0");
        const density = control("density");
        const transparency = settingOf(control("transparency"));
        density.forceActiveFocus(Qt.TabFocusReason);
        const scrolled = scroller.contentY;
        verify(scrolled > 0, "premise: the focus scrolls the page");
        const rest = transparency.mapToItem(view, 10, 10);
        pivot().forceActiveFocus(Qt.TabFocusReason);
        scroller.contentY = 0;
        mouseMove(view, rest.x, rest.y);
        density.forceActiveFocus(Qt.TabFocusReason);
        compare(scroller.contentY, scrolled);
        waitForRendering(view);
        wait(50);
        compare(kicker(), "abstände", "not the setting that came to lie under the pointer");
    }

    function test_a_press_of_a_finger_explains_what_it_lands_on() {
        const contrast = control("contrast");
        const finger = touchEvent(contrast);
        finger.press(0, contrast, 10, contrast.height / 2).commit();
        compare(kicker(), "mehr kontrast");
        finger.release(0, contrast, 10, contrast.height / 2).commit();
    }

    function test_an_open_list_covers_the_settings_beneath_it() {
        turnTo(3);
        const wide = control("tilingWide");
        mouseClick(wide, 10, 10);
        const tall = control("tilingTall").mapToItem(view, 10, 10);
        tryVerify(() => findChild(view, "floats").childAt(tall.x, tall.y) !== null, 5000, "premise: the list lies over the next field");
        mouseMove(view, tall.x, tall.y);
        compare(kicker(), "breiter bildschirm");
    }

    function test_the_ring_of_a_place_is_whole_at_the_top_of_the_window_and_clear_of_the_stage_data() {
        return [{ tag: "sideways", width: 900 }, { tag: "stacked", width: 560 }];
    }

    function test_the_ring_of_a_place_is_whole_at_the_top_of_the_window_and_clear_of_the_stage(data) {
        host.width = data.width;
        waitForRendering(view);
        pivot().forceActiveFocus(Qt.TabFocusReason);
        const reach = Geometry.focusRingOffset + Geometry.focusRingWidth;
        for (let place = 0; place < view.places.length; place++) {
            turnTo(place);
            ringIsWholeVertically(view.places[place].title);
            const title = findChild(pivot(), `title-${place}`);
            const top = title.mapToItem(view, 0, 0).y;
            verify(top - reach >= 0, `top ${top}`);
            verify(findChild(view, "stage").y - (top + title.height + reach) >= Tokens.spaceXs);
        }
    }

    function test_the_advice_on_a_picture_is_found_while_it_stands() {
        const advice = findChild(view, "groundAdvice");
        view.sayGround("Dieses Bild ist unruhig.");
        compare(spoken(advice, Accessible.StaticText), ["Dieses Bild ist unruhig."]);
        view.sayGround("");
        compare(spoken(advice, Accessible.StaticText), []);
    }

    function test_the_segments_are_read_as_their_field_and_the_choice() {
        view.parent.width = 1000;
        waitForRendering(view);
        const said = name => spoken(control(name), Accessible.RadioButton)[0];
        compare(said("theme"), "thema hell");
        compare(said("background"), "muster und bild einfarbig");
        control("background").choose(2);
        compare(said("background"), "muster und bild himmel");
        compare(said("skyAccent"), "akzent rosé");
        control("skyAccent").choose(1);
        compare(said("skyAccent"), "akzent himmel");
    }

    function test_a_broken_file_keeps_the_defaults_and_locks_the_fields_with_the_cause_and_the_remedy() {
        ignoreWarning(/settings.json holds no JSON object/);
        host.app.userText = "{ not json";
        let writes = 0;
        host.app.writeRequested.connect(() => writes++);
        for (const name of ["searchEscape", "background", "contrast", "transparency", "theme"]) {
            verify(control(name).disabled, name);
            compare(control(name).disabledReason, "datei nicht lesbar", name);
            verify(!findChild(control(name), "why").visible, `${name} leaves the cause to the one sentence`);
        }
        faultStandsOnceAbove("Korrigiere oder lösche die Datei");
        control("background").choose(1);
        compare(writes, 0);
        compare(host.app.userText, "{ not json");
        compare(control("background").currentIndex, 0);
    }

    function faultStandsOnceAbove(remedy: string) {
        const fault = findChild(view, "fault");
        verify(fault.visible && fault.text.includes(remedy), fault.text);
        for (let place = 0; place < view.places.length; place++) {
            turnTo(place);
            compare(AccessibleNodes.under(view).filter(node => node.name === fault.text).length, 1);
            verify(fault.y >= pivot().y + pivot().height && fault.y + fault.height <= page(place).y);
        }
    }

    function test_a_newer_file_locks_the_fields_and_says_it_comes_from_a_newer_version() {
        host.app.userText = '{"version":2,"searchEscape":"back"}';
        compare(control("searchEscape").currentIndex, 1, "it is still read");
        verify(control("searchEscape").disabled);
        compare(control("searchEscape").disabledReason, "datei zu neu");
        faultStandsOnceAbove("Aktualisiere rekta");
        control("searchEscape").activated(0);
        compare(host.app.userText, '{"version":2,"searchEscape":"back"}');
    }

    function test_a_usable_file_leaves_the_fields_enabled() {
        for (const name of ["searchEscape", "background", "contrast", "transparency", "theme"])
            verify(!control(name).disabled, name);
    }

    function test_a_ground_the_shell_does_not_know_shows_as_einfarbig_as_the_shell_draws_it() {
        host.app.userText = '{"version":1,"background":"something else"}';
        compare(control("background").currentIndex, 0);
        verify(host.backdrop.solid && !host.backdrop.pictured);
        host.app.userText = '{"version":1,"background":"rekta"}';
        compare(control("background").currentIndex, 1);
    }

    function test_a_missing_file_keeps_the_defaults() {
        compare(host.app.userText, "");
        compare(control("background").currentIndex, 0);
        compare(control("searchEscape").currentIndex, 0);
    }

    function test_the_app_reads_the_picture_of_sky_once_off_the_gui_thread() {
        const probe = Array.from(view.data).find(child => child instanceof Image);
        compare(probe.source, view.sky.url);
        compare(probe.status, Image.Loading, "nothing waits for it");
        tryCompare(probe, "status", Image.Ready);
    }

    function test_the_ground_follows_a_hand_edit_after_a_choice_made_here() {
        control("background").choose(1);
        host.app.userText = '{"version":1,"background":"sky"}';
        compare(control("background").currentIndex, 2);
    }

    function test_a_choice_keeps_the_keys_the_app_does_not_know_also_a_start_tempo_of_old() {
        host.app.userText = '{"version":1,"accent":"ink","startTempo":"rekta"}';
        control("background").choose(1);
        compare(written().accent, "ink");
        compare(written().startTempo, "rekta");
        compare(written().background, "rekta");
    }

    function test_escape_in_a_text_field_does_not_go_back_but_outside_it_does() {
        pivot().select(1);
        compare(pivot().currentIndex, 1);
        const field = createTemporaryObject(fieldComponent, view);
        const input = findChild(field, "input");
        input.forceActiveFocus();
        verify(input.activeFocus);
        keyClick(Qt.Key_Escape);
        compare(pivot().currentIndex, 1);
        pivot().forceActiveFocus();
        keyClick(Qt.Key_Escape);
        compare(pivot().currentIndex, 0);
    }

    function test_escape_in_an_open_select_closes_its_list_and_does_not_go_back() {
        pivot().select(1);
        const select = control("searchEscape");
        select.forceActiveFocus();
        keyClick(Qt.Key_Space);
        verify(select.expanded);
        keyClick(Qt.Key_Escape);
        verify(!select.expanded);
        compare(pivot().currentIndex, 1);
        keyClick(Qt.Key_Escape);
        compare(pivot().currentIndex, 0);
    }

    function test_the_theme_hands_its_focus_over_when_segments_and_select_trade_places() {
        view.parent.width = view.minimumWidth;
        waitForRendering(view);
        verify(control("theme").visible, "compact: the segments fit");
        control("theme").forceActiveFocus();
        Prefs.density = "comfortable";
        tryCompare(control("themeSelect"), "visible", true);
        compare(view.Window.activeFocusItem, control("themeSelect"), "the focus moves to the select");
        keyClick(Qt.Key_Down);
        compare(control("themeSelect").currentIndex, 1, "the keys act on the control in sight");
        Prefs.density = "compact";
        tryCompare(control("theme"), "visible", true);
        compare(view.Window.activeFocusItem, control("theme"), "and back to the segments");
    }

    function test_the_theme_select_shows_the_saved_theme_and_chooses_through_the_same_steps() {
        host.app.userText = '{"version":1,"theme":"dusk"}';
        Prefs.density = "comfortable";
        view.parent.width = view.minimumWidth;
        tryCompare(control("themeSelect"), "visible", true);
        compare(control("themeSelect").currentIndex, 2, "dämmerung as saved");
        compare(control("themeSelect").Accessible.name, "thema dämmerung");
        control("themeSelect").choose(3);
        compare(written().theme, "system");
        compare(written().ground, "black");
        compare(host.runs.length, 1);
        compare(host.runs[0][2], "org.kde.breezedark.desktop");
        compare(Tokens.color, Tokens.black);
    }

    function test_a_broken_file_locks_the_theme_in_segments_where_its_options_fit_and_in_the_select_where_not() {
        ignoreWarning(/settings.json holds no JSON object/);
        host.app.userText = "{ not json";
        view.parent.width = view.minimumWidth;
        waitForRendering(view);
        verify(control("theme").visible, "the options fit, the reason goes below them");
        verify(!control("themeSelect").visible);
        compare(control("theme").disabledReason, "datei nicht lesbar");
        Prefs.density = "comfortable";
        tryCompare(control("themeSelect"), "visible", true);
        compare(control("themeSelect").disabledReason, "datei nicht lesbar");
    }
    // A picture written for the test, by URL as the file dialog hands one over.
    function pictureFile(name: string, width: int, height: int, fill: color, marks: var): url {
        verify(files.writePicture(name, width, height, fill, marks), `${name} is written`);
        return `file://${files.path(name)}`;
    }

    // Lines of `lineWidth` px every 16 px.
    function stripes(name: string, width: int, height: int, colour: color, fill = "white", lineWidth = 8): url {
        const marks = [];
        for (let x = 0; x < width; x += 16)
            marks.push({ x: x, y: 0, width: lineWidth, height: height, color: colour });
        return pictureFile(name, width, height, fill, marks);
    }

    function gradient(name: string): url {
        const marks = [];
        for (let x = 0; x < 160; x++)
            marks.push({ x: x, y: 0, width: 1, height: 90, color: Qt.hsva(x / 160 * 0.8, 1, 1, 1) });
        return pictureFile(name, 160, 90, "white", marks);
    }

    // The advice said on a picture chosen from the dialog, once its measuring has answered.
    function adviceOn(file: url): string {
        view.choosePicture(file);
        tryCompare(measuredSpy, "count", 1, 10000);
        return control("groundAdvice").text;
    }

    // The space between the ground's choice (segments, or the select where they do not fit) and the advice under it.
    function adviceGapBelowChoice(): real {
        const choice = control("background").visible ? control("background") : control("backgroundSelect");
        return control("groundAdvice").mapToItem(choice, 0, 0).y - choice.height;
    }

    function test_bild_waehlen_asks_for_the_platforms_file_dialog_by_pointer_and_keys() {
        const button = control("choosePicture");
        compare(button.text, "bild wählen…");
        verify(isInside(button, groupAt("hintergrund")));
        // The focus brings it into sight.
        button.forceActiveFocus();
        mouseClick(button);
        compare(pictureWantedSpy.count, 1);
        keyClick(Qt.Key_Space);
        compare(pictureWantedSpy.count, 2);
    }

    function test_a_picture_chosen_becomes_the_ground_at_once_and_eigenes_bild_can_be_chosen_from_then_on() {
        const file = pictureFile("calm.png", 160, 90, "#808080", []);
        view.choosePicture(file);
        compare(written().background, "picture");
        compare(written().backgroundPicture, files.path("calm.png"));
        compare(control("background").currentIndex, 3);
        tryVerify(() => host.backdrop.settled && host.backdrop.pictureStatus === Image.Ready);
        compare(host.backdrop.picture, view.ownPicture.url, "the shell shows it");
        tryCompare(view.ownPicture, "status", PictureFile.Ready);
        compare(Array.from(control("background").disabledOptions), []);
        control("background").choose(0);
        compare(written().background, "solid");
        control("background").forceActiveFocus();
        keyClick(Qt.Key_End);
        compare(written().background, "picture", "the keys reach it");
        compare(written().backgroundPicture, files.path("calm.png"));
    }

    function test_a_calm_picture_that_keeps_the_glass_grey_gets_no_advice() {
        compare(adviceOn(pictureFile("grey.png", 160, 90, "#808080", [])), "");
        verify(!control("groundAdvice").visible);
        compare(announcedSpy.count, 0);
    }

    function test_each_picture_the_advice_speaks_against_gets_its_words_once_beneath_the_choice_and_the_choice_stands() {
        verify(files.write("notes.png", "not a picture"));
        const cases = [
            [stripes("busy.png", 1280, 720, "black"), "Dieses Bild ist unruhig. Glas und Schrift bleiben lesbar."],
            [gradient("tinted.png"), "Dieses Bild färbt das Glas. Die Schrift bleibt lesbar."],
            [stripes("both.png", 1280, 720, "black", "#00ff00", 2), "Dieses Bild ist unruhig und färbt das Glas. Glas und Schrift bleiben lesbar."],
            [`file://${files.path("notes.png")}`, "Dieses Bild kann rekta nicht zeigen. Nimm ein anderes."]
        ];
        for (const [file, words] of cases) {
            measuredSpy.clear();
            announcedSpy.clear();
            compare(adviceOn(file), words);
            const advice = control("groundAdvice");
            verify(advice.visible);
            // The column lays its children out in the next polish, so the choice may have grown (its words wrapping) before the advice moved.
            tryVerify(() => Math.abs(adviceGapBelowChoice() - Tokens.spaceXs) < 0.01, 5000, "right beneath the choice");
            compare(written().background, "picture", `${words}: the choice stands`);
            compare(written().backgroundPicture, view.groundCheck.pathOf(file));
            compare(announcedSpy.count, 1, `${words}: said once`);
            compare(announcedSpy.signalArguments[0][0], words);
        }
        tryVerify(() => host.shellPicture.reported);
    }

    function test_the_next_choice_takes_the_advice_away() {
        verify(adviceOn(stripes("busy.png", 1280, 720, "black")) !== "");
        control("background").choose(0);
        compare(control("groundAdvice").text, "");
        verify(!control("groundAdvice").visible);
        control("background").choose(3);
        compare(control("groundAdvice").text, "", "choosing it again measures it again, and nothing stands meanwhile");
        tryCompare(measuredSpy, "count", 2, 10000);
        compare(control("groundAdvice").text, "Dieses Bild ist unruhig. Glas und Schrift bleiben lesbar.");
        compare(announcedSpy.count, 2, "said again for the new choice");
    }

    function test_a_later_choice_overtakes_a_measuring_still_running() {
        view.choosePicture(stripes("large.png", 4000, 3000, "black"));
        control("background").choose(2);
        tryCompare(measuredSpy, "count", 1, 20000);
        compare(written().background, "sky", "sky stays");
        compare(control("groundAdvice").text, "", "no advice on the picture left behind");
        compare(announcedSpy.count, 0);
    }

    function test_the_advice_measures_the_picture_as_seen_over_the_bg_of_the_theme_on_screen() {
        const marks = [];
        for (let x = 0; x < 160; x += 4)
            marks.push({ x: x, y: 0, width: 1, height: 90, color: "transparent" });
        const lines = pictureFile("lines.png", 160, 90, "white", marks);
        compare(adviceOn(lines), "", "light: the lines show a bg as light as the picture");
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        measuredSpy.clear();
        compare(adviceOn(lines), "Dieses Bild ist unruhig. Glas und Schrift bleiben lesbar.", "dark: dark lines on white");
    }

    function test_an_own_picture_that_is_gone_stays_chosen_in_grey_says_why_and_the_shell_shows_bg() {
        ignoreWarning("rekta-shell: the ground picture shows bg alone: its file is missing");
        host.app.userText = JSON.stringify({ version: 1, background: "picture", backgroundPicture: files.path("gone.png") });
        host.shell.userText = host.app.userText;
        const segments = control("background");
        compare(segments.currentIndex, 3);
        tryCompare(findChild(segments, "why"), "text", "eigenes bild fehlt");
        compare(Array.from(segments.disabledOptions), [3]);
        compare(findChild(segments, "slide").color, Tokens.color.disabled);
        tryVerify(() => host.backdrop.picture.toString() === "" && host.backdrop.settled);
        verify(host.backdrop.solid);
        tryVerify(() => host.shellPicture.reported);
    }

    function test_an_own_picture_qt_cannot_read_says_so_beside_the_choice() {
        verify(files.write("notes.png", "not a picture"));
        ignoreWarning("rekta-shell: the ground picture shows bg alone: its file holds no picture Qt can read");
        host.app.userText = JSON.stringify({ version: 1, background: "picture", backgroundPicture: files.path("notes.png") });
        host.shell.userText = host.app.userText;
        tryCompare(findChild(control("background"), "why"), "text", "eigenes bild nicht lesbar");
        tryVerify(() => host.shellPicture.reported);
    }

    // The place "steuerung": the sizes of the side panel's tiles

    function sizeSelect(area: string): var {
        return findChild(control(`tile-${area}`), "size");
    }

    function areaKeys(): var {
        return ["sound", "network", "bluetooth", "doNotDisturb", "battery", "session"];
    }

    function test_steuerung_comes_after_start_with_the_group_kacheln_and_one_row_for_each_tile_in_the_grids_order() {
        pivot().select(2);
        compare(view.places[2].title, "steuerung");
        compare(view.places[2].groups, ["kacheln"]);
        compare(areaKeys().map(area => findChild(control(`tile-${area}`), "name").text), ["ton", "netz", "bluetooth", "nicht stören", "akku", "sitzung"]);
        const rows = areaKeys().map(area => control(`tile-${area}`));
        for (let k = 1; k < rows.length; k++)
            verify(rows[k].mapToItem(view, 0, 0).y > rows[k - 1].mapToItem(view, 0, 0).y, "in the grid's order");
    }

    function test_each_row_has_a_select_of_klein_and_breit_that_says_klein_without_a_choice() {
        for (const area of areaKeys()) {
            const select = sizeSelect(area);
            compare(select.options.map(option => option.text), ["klein", "breit"], area);
            compare(select.currentText, "klein", area);
        }
        compare(sizeSelect("battery").Accessible.name, "größe von akku klein", "the row of a tile this machine lacks stays");
    }

    function test_a_choice_writes_the_list_keeps_the_other_keys_and_the_shell_follows() {
        host.app.userText = '{"version":1,"density":"compact","futureKey":[1]}';
        sizeSelect("sound").choose(1);
        compare(written().panelWide, ["sound"]);
        compare(written().density, "compact");
        compare(written().futureKey, [1]);
        compare(host.shell.value("panelWide"), ["sound"]);
        sizeSelect("session").choose(1);
        compare(written().panelWide, ["sound", "session"]);
        sizeSelect("sound").choose(0);
        compare(written().panelWide, ["session"]);
        compare(sizeSelect("sound").currentText, "klein");
        compare(sizeSelect("session").currentText, "breit");
    }

    function test_a_change_by_hand_shows_in_the_rows_at_once_and_a_name_that_is_no_area_stays_in_the_file() {
        host.app.userText = '{"version":1,"panelWide":["sunset","session"]}';
        compare(sizeSelect("session").currentText, "breit");
        compare(sizeSelect("sound").currentText, "klein");
        sizeSelect("session").choose(0);
        compare(written().panelWide, ["sunset"]);
    }

    function test_a_row_is_chosen_from_the_keyboard_and_the_screen_reader_says_the_size() {
        const select = sizeSelect("network");
        select.forceActiveFocus(Qt.TabFocusReason);
        compare(select.Accessible.name, "größe von netz klein");
        keyClick(Qt.Key_Down);
        compare(written().panelWide, ["network"]);
        compare(select.Accessible.name, "größe von netz breit");
        verify(select.activeFocus);
    }

    function test_a_broken_file_locks_the_rows_with_the_cause_and_writes_nothing() {
        ignoreWarning(/settings.json holds no JSON object/);
        host.app.userText = "{ not json";
        for (const area of areaKeys()) {
            compare(sizeSelect(area).disabledReason, "datei nicht lesbar", area);
            compare(sizeSelect(area).currentText, "klein", area);
        }
        sizeSelect("sound").choose(1);
        compare(host.app.userText, "{ not json");
    }
}
