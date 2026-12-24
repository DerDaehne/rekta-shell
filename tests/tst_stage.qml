pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import DBusCounterpart
import Rekta
import Settings
import SettingsApp
import "ContactSheets.js" as ContactSheets

TestCase {
    id: testCase

    name: "Stage"
    visible: true
    when: windowShown
    width: 1440
    height: 900

    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var host: null
    readonly property var view: host?.view ?? null
    readonly property var stage: view ? findChild(view, "stage") : null

    Component {
        id: hostComponent

        Item {
            id: hostRoot

            property alias view: inner
            property alias app: appSettings
            property alias pins: pinsFile
            property var tiling: testCase.tilingFacts({})

            width: 1440
            height: 900

            Layers {
                id: appSettings

                writable: true
                onWriteRequested: text => userText = text
            }

            Binding {
                target: Prefs
                property: "contrast"
                value: appSettings.value("contrast")
            }

            Binding {
                target: Prefs
                property: "transparency"
                value: appSettings.value("transparency")
            }

            Binding {
                target: Prefs
                property: "density"
                value: appSettings.value("density")
            }

            Binding {
                target: Prefs
                property: "accent"
                value: appSettings.accent
            }

            Binding {
                target: Prefs
                property: "theme"
                value: appSettings.theme
            }

            FakeStartFile {
                id: pinsFile

                text: '{"pinned":[{"id":"browser","columns":2,"rows":2},{"id":"files","columns":2},{"id":"music"},{"id":"notes"}]}'
            }

            Rectangle {
                anchors.fill: parent
                color: Tokens.color.bg
            }

            SettingsView {
                id: inner

                anchors.fill: parent
                settings: appSettings
                startFile: pinsFile
                tiling: hostRoot.tiling
                apps: [["browser", "Browser"], ["files", "Dateien"], ["music", "Musik"], ["notes", "Notizen"], ["mail", "Post"]].map(([id, name]) => ({ id, name, icon: "" }))
            }
        }
    }

    function tilingFacts(changes: var): var {
        return Object.assign({ installed: true, kwinrc: "", option: "[Plugins]\nkrohnkiteEnabled=true\n", shortcut: "Super+U", inRekta: true }, changes);
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop|Unable to assign/);
        Prefs.motion = "off";
        host = createTemporaryObject(hostComponent, testCase);
        waitForRendering(view);
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
    }

    function part(name: string): var {
        return findChild(stage, name);
    }

    function show(place: int) {
        findChild(view, "pivot").select(place);
        tryVerify(() => view.shownPlace === place && !findChild(view, "turn").running);
    }

    // The software renderer repaints only what changed; a resized window repaints whole.
    function repaintWhole() {
        host.width -= 1;
        waitForRendering(view);
        host.width += 1;
        waitForRendering(view);
    }

    // Every place at three widths, light and dark, over the picture sky.
    function test_contact_sheet() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        host.app.userText = '{"background":"sky","panelWide":["sound","session"],"tilingGap":"narrow"}';
        for (const theme of ["light", "dark"]) {
            Prefs.systemColorScheme = theme === "light" ? Qt.ColorScheme.Light : Qt.ColorScheme.Dark;
            for (const [width, height] of [[1440, 900], [824, 698], [400, 820]]) {
                host.width = width;
                host.height = height;
                for (let place = 0; place < view.places.length; place++) {
                    show(place);
                    wait(100);
                    repaintWhole();
                    grabImage(host).save(`stage-${width}-${theme}-${view.places[place].title}.png`);
                }
            }
        }
    }

    // What the pictures of the places leave out: Escape in the search, more contrast, less transparency, the grounds,
    // comfortable density, the other arrangements and many pinned apps.
    function test_contact_sheet_of_the_choices() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        const choices = {
            contrast: [0, '{"background":"sky","contrast":"more"}'],
            opaque: [0, '{"background":"sky","transparency":"reduce"}'],
            echo: [0, '{"background":"rekta"}'],
            plain: [0, '{}'],
            dusk: [0, '{"background":"sky","theme":"dusk","skyAccent":"himmel"}'],
            comfortable: [0, '{"background":"sky","density":"comfortable"}'],
            typed: [1, '{"background":"sky","searchEscape":"back"}'],
            columns: [3, '{"background":"sky","tilingWide":"columns","tilingTall":"halves","tilingGap":"wide"}'],
            free: [3, '{"background":"sky","tiling":"off"}'],
            panel: [2, '{"background":"sky","panelWide":["sound","network","bluetooth","doNotDisturb","battery","session"]}']
        };
        for (const choice in choices) {
            const [place, text] = choices[choice];
            host.app.userText = '{"background":"sky"}';
            show(place);
            wait(50);
            host.app.userText = text;
            wait(50);
            repaintWhole();
            grabImage(host).save(`stage-choice-${choice}.png`);
        }
    }

    // Where a window of a small screen stands, in shares of the room above its bar, to three places.
    function boxOf(name: string, index: int): var {
        const window = findChild(part(name), `window-${index}`);
        const share = (length, whole) => Math.round(length / whole * 1000) / 1000;
        return [share(window.x, window.parent.width), share(window.y, window.parent.height), share(window.width, window.parent.width), share(window.height, window.parent.height)];
    }

    function wordsShown(): var {
        return [part("kicker").text, part("word").text];
    }

    function framesWhile(act: var): int {
        let frames = 0;
        const count = () => frames++;
        waitForRendering(view, 100);
        wait(200);
        const window = view.Window.window;
        window.frameSwapped.connect(count);
        act();
        wait(500);
        window.frameSwapped.disconnect(count);
        return frames;
    }

    function test_each_place_has_its_scene_and_opens_with_its_words() {
        const opened = [];
        for (let place = 0; place < view.places.length; place++) {
            show(place);
            opened.push([part("wideScreen").scene, ...wordsShown()]);
        }
        compare(opened, [["windows", "thema", "hell"], ["start", "angeheftet", "4 apps"], ["panel", "kacheln im seitenpanel", "alle klein"], ["windows", "breiter bildschirm", "eins groß links"], ["windows", "klänge", "an"]]);
    }

    function test_every_setting_that_changes_is_named_with_its_choice_data() {
        return [
            { tag: "background", place: 0, text: '{"background":"rekta"}', words: ["muster und bild", "kachelmuster"] },
            { tag: "a ground with its theme", place: 0, text: '{"background":"sky","theme":"dusk"}', words: ["muster und bild", "himmel"] },
            { tag: "theme", place: 0, text: '{"theme":"dusk"}', words: ["thema", "dämmerung"] },
            { tag: "contrast", place: 0, text: '{"contrast":"more"}', words: ["mehr kontrast", "an"] },
            { tag: "transparency", place: 0, text: '{"transparency":"reduce"}', words: ["weniger transparenz", "an"] },
            { tag: "density", place: 0, text: '{"density":"comfortable"}', words: ["abstände", "bequem"] },
            { tag: "escape", place: 1, text: '{"searchEscape":"back"}', words: ["escape in der suche", "leert die suche, zurück zum ort davor"] },
            { tag: "recent", place: 1, text: '{"showRecent":false}', words: ["zuletzt zeigen", "aus"] },
            { tag: "panel", place: 2, text: '{"panelWide":["battery"]}', words: ["kacheln im seitenpanel", "1 breit"] },
            { tag: "tiling", place: 3, text: '{"tiling":"off"}', words: ["fenster kacheln", "aus"] },
            { tag: "wide", place: 3, text: '{"tilingWide":"columns"}', words: ["breiter bildschirm", "alle nebeneinander"] },
            { tag: "tall", place: 3, text: '{"tilingTall":"halves"}', words: ["hochkanter bildschirm", "immer halbieren"] },
            { tag: "gap", place: 3, text: '{"tilingGap":"wide"}', words: ["abstand", "breit"] },
            { tag: "sounds", place: 4, text: '{"sounds":false}', words: ["klänge", "aus"] }
        ];
    }

    function test_every_setting_that_changes_is_named_with_its_choice(data) {
        show(data.place);
        host.app.userText = data.text;
        tryVerify(() => same(wordsShown(), data.words), 1000, JSON.stringify(wordsShown()));
        verify(part("sentence").text !== "");
    }

    function same(first: var, second: var): bool {
        return JSON.stringify(first) === JSON.stringify(second);
    }

    function test_the_ground_accent_and_density_on_the_small_screen_are_those_chosen() {
        const ground = part("ground");
        compare(ground.solid, true);
        host.app.userText = '{"background":"rekta"}';
        compare(ground.solid, false);
        compare(ground.picture.toString(), "");
        host.app.userText = '{"background":"sky"}';
        verify(ground.picture.toString().endsWith("1920x1080.webp"));
        verify(ground.decodeSize.width < 1000, "read no larger than it is shown");
        const chosen = findChild(part("window-1"), "row-0");
        const height = chosen.height;
        compare(chosen.color, Tokens.color.accent);
        verify(!Qt.colorEqual(chosen.color, Tokens.color.textPrimary), "the accent of the sky");
        host.app.userText = '{"density":"comfortable"}';
        tryVerify(() => chosen.height > height);
    }

    function test_two_loose_windows_stand_at_aussehen_and_four_as_arranged_elsewhere() {
        const there = () => [0, 1, 2, 3].filter(index => part(`window-${index}`).visible).length;
        tryVerify(() => there() === 2);
        show(4);
        tryVerify(() => there() === 4);
        compare(boxOf("wideScreen", 0), [0, 0, 0.5, 1]);
    }

    function test_the_small_windows_stand_as_the_arrangement_says_data() {
        return [
            { tag: "left", key: "tilingWide", screen: "wideScreen", first: [0, 0, 0.5, 1], last: [0.5, 0.667, 0.5, 0.333] },
            { tag: "columns", key: "tilingWide", screen: "wideScreen", first: [0, 0, 0.25, 1], last: [0.75, 0, 0.25, 1] },
            { tag: "top", key: "tilingTall", screen: "tallScreen", first: [0, 0, 1, 0.5], last: [0, 0.833, 1, 0.167] },
            { tag: "halves", key: "tilingTall", screen: "tallScreen", first: [0, 0, 1, 0.5], last: [0.5, 0.75, 0.5, 0.25] }
        ];
    }

    function test_the_small_windows_stand_as_the_arrangement_says(data) {
        show(3);
        host.app.userText = JSON.stringify({ [data.key]: data.tag });
        compare(boxOf(data.screen, 0), data.first);
        compare(boxOf(data.screen, 3), data.last);
    }

    function test_the_gap_chosen_lies_between_the_windows_and_at_the_edge() {
        show(3);
        host.app.userText = '{"tilingGap":"wide"}';
        const [first, second] = [0, 1].map(index => findChild(part("wideScreen"), `window-${index}`));
        compare(first.x, Tokens.spaceM);
        compare(first.y, Tokens.spaceM);
        fuzzyCompare(second.x - first.x - first.width, Tokens.spaceM, 0.01);
    }

    function test_while_nothing_is_chosen_the_persons_own_arrangement_and_gap_show() {
        host.tiling = tilingFacts({ kwinrc: "[Script-krohnkite]\nscreenDefaultLayout=:columns\nscreenGapBetween=12\n" });
        show(3);
        compare(boxOf("wideScreen", 1).map(share => Math.round(share * 10) / 10), [0.3, 0, 0.2, 1]);
        compare(findChild(part("wideScreen"), "window-0").x, 12);
        compare(part("word").text, "alle nebeneinander");
    }

    function test_an_arrangement_of_ones_own_without_a_word_here_shows_one_window_that_fills_the_screen() {
        host.tiling = tilingFacts({ kwinrc: "[Script-krohnkite]\nscreenDefaultLayout=:spiral\n" });
        show(3);
        compare(boxOf("wideScreen", 0), [0, 0, 1, 1]);
        verify(!findChild(part("wideScreen"), "window-1").visible);
        compare(part("word").text, "eigene anordnung");
    }

    function test_with_tiling_off_the_windows_lie_over_each_other() {
        show(3);
        host.app.userText = '{"tiling":"off","tilingWide":"columns"}';
        const [first, second] = [0, 1].map(index => findChild(part("wideScreen"), `window-${index}`));
        verify(second.x < first.x + first.width && second.y < first.y + first.height && second.y > first.y);
    }

    function test_a_tile_of_the_panel_is_as_wide_as_chosen() {
        show(2);
        const [battery, network] = ["battery", "network"].map(key => part(`stage-${key}`));
        compare(battery.width, network.width);
        host.app.userText = '{"panelWide":["battery"]}';
        compare(battery.width, 2 * network.width + Tokens.spaceS);
    }

    function test_the_small_start_shows_the_pinned_apps_in_their_sizes_and_order() {
        show(1);
        const [browser, music] = ["browser#1", "music#1"].map(key => part(`stage-${key}`));
        compare(browser.width, browser.height);
        compare(browser.width, 2 * Tokens.tileUnit + Tokens.spaceS);
        host.pins.move(2, 0);
        compare(music.x, 0);
        compare(music.y, 0);
        verify(browser.x > 0, "the same tile, moved");
        host.pins.unpin(0);
        tryVerify(() => part("stage-music#1") === null);
        compare(browser.x, 0);
    }

    function test_many_pinned_apps_stay_in_sight() {
        show(1);
        host.pins.text = JSON.stringify({ pinned: Array.from({ length: 9 }, () => ({ id: "mail", columns: 4, rows: 2 })) });
        const last = part("stage-mail#9");
        const foot = last.mapToItem(stage, 0, last.height).y;
        verify(foot < part("bar").mapToItem(stage, 0, 0).y, `${foot}`);
    }

    function test_zuletzt_leaves_the_small_start_with_its_switch() {
        show(1);
        tryVerify(() => part("recent").visible);
        host.app.userText = '{"showRecent":false}';
        tryVerify(() => !part("recent").visible);
    }

    function test_a_choice_for_escape_is_played_once_and_ends_in_the_start_data() {
        return [
            { tag: "close", from: "back", scenes: ["start", "windows", "start"] },
            { tag: "back", from: "close", scenes: ["start"] }
        ];
    }

    function test_a_choice_for_escape_is_played_once_and_ends_in_the_start(data) {
        host.app.userText = JSON.stringify({ searchEscape: data.from });
        show(1);
        const seen = [];
        const wide = part("wideScreen");
        const look = () => seen.push(wide.scene);
        host.app.userText = JSON.stringify({ searchEscape: data.tag });
        compare(wide.typed, "bild");
        look();
        wide.sceneChanged.connect(look);
        tryCompare(stage, "play", "", 3 * Tokens.durationLevel);
        wide.sceneChanged.disconnect(look);
        compare(seen, data.scenes);
        compare(wide.typed, "");
    }

    function test_the_windows_glide_and_turn_round_where_they_are() {
        show(3);
        Prefs.motion = "on";
        const first = findChild(part("wideScreen"), "window-0");
        const [half, quarter] = [first.width, first.width / 2];
        host.app.userText = '{"tilingWide":"columns"}';
        tryVerify(() => first.width < 0.9 * half);
        const turned = first.width;
        verify(turned > quarter, "on its way");
        host.app.userText = '{"tilingWide":"left"}';
        verify(Math.abs(first.width - turned) < 1, "no jump");
        tryCompare(first, "width", half);
    }

    function test_the_small_start_sent_away_midway_leaves_from_where_it_stands() {
        Prefs.motion = "on";
        findChild(view, "pivot").select(1);
        const arriving = () => part("start") ? findChild(part("start"), "sections") : null;
        tryVerify(() => arriving()?.shift < 24 && arriving().shift > 4);
        const stood = arriving().shift;
        findChild(view, "pivot").select(0);
        verify(Math.abs(arriving().shift - stood) < 1, `${stood} to ${arriving().shift}`);
        verify(arriving().visible, "it fades from where it stands");
        tryVerify(() => !arriving().visible);
    }

    function test_under_reduced_motion_every_change_stands_at_once() {
        findChild(view, "pivot").select(1);
        compare(findChild(part("start"), "sections").shift, 0);
        compare(findChild(part("start"), "sections").opacity, 1);
        compare(part("recent").opacity, 1);
        findChild(view, "pivot").select(2);
        compare(part("panel").shift, 0);
        verify(!part("start").visible || !findChild(part("start"), "sections").visible);
        findChild(view, "pivot").select(3);
        compare(stage.split, 1);
    }

    function test_at_rest_nothing_is_drawn_at_any_place() {
        Prefs.motion = "on";
        for (let place = 0; place < view.places.length; place++) {
            show(place);
            wait(1200);
            compare(framesWhile(() => {}), 0, view.places[place].title);
        }
        verify(framesWhile(() => host.app.userText = '{"tilingWide":"columns","sounds":false}') > 0, "the count sees a change");
    }

    function test_a_screen_reader_hears_one_sentence_and_nothing_of_the_picture() {
        for (let place = 0; place < view.places.length; place++) {
            show(place);
            compare(AccessibleNodes.under(stage).map(node => node.name), [`So sieht es aus: ${wordsShown().join(", ")}.`]);
        }
    }

    function test_tab_never_stops_on_the_stage() {
        const inStage = item => item !== null && (item === stage || inStage(item.parent));
        for (let place = 0; place < view.places.length; place++) {
            show(place);
            const stops = new Set();
            for (let k = 0; k < 30; k++) {
                keyClick(Qt.Key_Tab);
                verify(!inStage(view.Window.window.activeFocusItem));
                stops.add(view.Window.window.activeFocusItem);
            }
            verify(stops.size > 1, "Tab went round");
        }
    }

    function test_a_press_on_the_stage_changes_nothing() {
        for (let place = 0; place < view.places.length; place++) {
            show(place);
            const before = host.app.userText;
            for (const [x, y] of [[0.2, 0.2], [0.8, 0.2], [0.8, 0.5], [0.5, 0.95]])
                mouseClick(stage, x * stage.width, y * part("wideScreen").height);
            compare(host.app.userText, before);
            compare(view.shownPlace, place);
        }
    }

    function test_the_stage_stands_beside_the_controls_and_in_a_narrow_window_above_them_and_lower() {
        const page = findChild(view, "page-0");
        const heightBeside = part("wideScreen").height;
        verify(stage.x >= page.x + page.width + Tokens.spaceXl);
        compare(stage.x + stage.width, view.width - Tokens.spaceXl);
        host.width = 400;
        host.height = 820;
        tryVerify(() => page.y >= stage.y + stage.height);
        verify(part("wideScreen").height < heightBeside);
        compare(page.width, view.width - 2 * Tokens.spaceM);
        host.width = Tokens.bpSidewaysScrollMin - 1;
        host.height = 700;
        tryVerify(() => stage.height <= (view.height - stage.y) / 2, 1000, "as wide as it could be it would take more than half");
    }

    function test_a_narrow_window_that_is_short_too_keeps_its_room_for_the_controls() {
        host.width = 400;
        host.height = Tokens.bpShortHeight;
        const page = findChild(view, "page-0");
        tryCompare(stage, "visible", false);
        compare(page.y, findChild(view, "pivot").height);
    }

    function test_at_fenster_a_tall_screen_stands_beside_the_wide_one_as_high() {
        show(3);
        const [wide, tall] = ["wideScreen", "tallScreen"].map(part);
        fuzzyCompare(tall.height, wide.height, 1);
        verify(tall.width < tall.height && wide.width > wide.height);
        verify(tall.mapToItem(stage, tall.width, 0).x <= stage.width + 1);
    }
}
