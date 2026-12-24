pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "AppBar"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    readonly property easingCurve landing: ({ type: Easing.Bezier, bezierCurve: Tokens.easeLanding })
    width: 1200
    height: 600

    Component {
        id: awayBarComponent

        AppBar {
            width: 800
            viewportHeight: 600
            area: Qt.size(800, 600)
            away: true
        }
    }

    // The bar along the bottom of a scene, with controls of every priority around its middle.
    Component {
        id: sceneComponent

        Item {
            id: scene

            property alias bar: appBar
            property real barWidth: 1200
            property real viewportHeight: 600
            property bool withCentre: false
            // A centre that opens a floating surface, as the clock opens the month.
            property bool withCentreOpener: false
            property bool backgroundShown: true

            width: 1200
            height: 600

            AppBar {
                id: appBar

                objectName: "bar"
                y: scene.height - height
                width: scene.barWidth
                viewportHeight: scene.viewportHeight
                area: Qt.size(scene.barWidth, scene.height)
                centre: scene.withCentre ? centreSlot : scene.withCentreOpener ? centreOpener : null

                AppBarButton { objectName: "back"; icon: "window"; text: "back"; priority: 3 }
                AppBarMiddle { objectName: "middle"; parts: ["konsole", "~/projects: build the shell and its tests"] }
                Rectangle { id: centreSlot; objectName: "centre"; visible: scene.withCentre; implicitWidth: 80; width: implicitWidth; height: 48; color: "transparent" }
                AppBarButton { objectName: "pause"; icon: "pause"; text: "pause"; priority: 2 }
                AppBarButton {
                    id: backgroundButton

                    objectName: "in the background"
                    icon: "window"
                    text: "in the background"
                    priority: 0
                    present: scene.backgroundShown
                    opens: backgroundSurface
                    onClicked: backgroundSurface.open = !backgroundSurface.open

                    FloatSurface { id: backgroundSurface; objectName: "background surface" }
                }
                AppBarButton { objectName: "messages"; icon: "bell"; text: "messages"; priority: 1; disabledReason: "comes with the panel" }
                AppBarButton { objectName: "theme"; icon: "theme"; text: "theme and colours"; priority: 1 }
                AppBarButton { objectName: "controls"; icon: "tune"; text: "controls"; priority: 0 }

                AppBarButton {
                    id: centreOpener

                    objectName: "centre opener"
                    icon: "search"
                    text: "month"
                    present: scene.withCentreOpener
                    opens: centreSurface
                    onClicked: centreSurface.open = !centreSurface.open

                    FloatSurface { id: centreSurface }
                }
            }
        }
    }

    Component {
        id: buttonComponent

        AppBarButton {
            icon: "search"
            text: "back"
        }
    }

    Component {
        id: spy

        SignalSpy {
            signalName: "clicked"
        }
    }

    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var scene
    property AppBar bar
    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })
    readonly property easingCurve easeIn: ({ type: Easing.Bezier, bezierCurve: Tokens.easeIn })
    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })

    function init() {
        KeyboardHand.leads = true;
        KeyboardHand.keyed = false;
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        // No news came before this test.
        Greet.runs = new Map();
    }

    // The theme, ground and contrast of a contact sheet's colour set.
    function useColours(set: string) {
        Prefs.theme = set === "light" ? "light" : "dark";
        Prefs.ground = set.startsWith("black") ? "black" : "normal";
        Prefs.contrast = set === "black-contrast" ? "more" : "system";
    }

    function cleanup() {
        Prefs.ground = "normal";
        Prefs.transparency = "system";
        Prefs.contrast = "system";
        Tips.hide();
        Tips.hiddenAt = -Infinity;
        Prefs.theme = "system";
        Prefs.density = "auto";
        Prefs.motion = "system";
    }

    function makeScene(properties) {
        scene = createTemporaryObject(sceneComponent, testCase, properties);
        bar = scene.bar;
        return scene;
    }

    function named(name: string): var {
        return findChild(scene, name);
    }

    function controls(): var {
        return ["back", "pause", "in the background", "messages", "theme", "controls"].map(named);
    }

    function endOf(item: Item): real {
        return item.x + item.width;
    }

    // Until the bar has laid itself out after a change: nothing fades or glides any more.
    function settle() {
        tryVerify(() => !bar.settling && !bar.gliding);
    }

    // Every item the bar lays out, in its order.
    function laidOut(): var {
        return ["back", "middle", "centre", "pause", "in the background", "messages", "theme", "controls"].map(named).concat([bar.more]);
    }

    function places(items: var): var {
        return items.map(item => ({ x: item.x, width: item.width }));
    }

    // Holds the glide of the bar that has begun.
    function holdGlide() {
        tryVerify(() => bar.gliding, 1000, "it glides");
        bar.reflow.run.pause();
    }

    // Where an item shows halfway through the glide: half the time along ease-base.
    function halfway(from: real, to: real): real {
        return from + (to - from) * easeBase.valueForProgress(0.5);
    }

    // Makes `change` and checks that no two shown items overlap while what goes fades out, and at every tenth of the glide
    // that follows. What comes waits unseen where it rests all along the glide and shows once the glide has ended.
    function checkClearAllAlong(what: string, change: var) {
        const before = laidOut().filter(item => item.visible);
        change();
        checkClear(`${what}, as it changes`);
        holdGlide();
        const coming = laidOut().filter(item => (item as AppBarButton)?.wanted && !before.includes(item));
        const resting = coming.map(item => item.x);
        for (let step = 0; step <= 10; step++) {
            bar.reflow.progress = step / 10;
            checkClear(`${what} at ${step / 10}`);
            coming.forEach((item, i) => {
                verify(!item.visible, `${what} at ${step / 10}: ${item.objectName} waits unseen`);
                compare(item.x, resting[i], `${what} at ${step / 10}: ${item.objectName} waits where it rests`);
            });
        }
        bar.reflow.run.complete();
        coming.forEach(item => verify(item.visible, `${what}: ${item.objectName} shows once the others have made room`));
        checkClear(`${what}, at rest`);
    }

    function checkClear(what: string) {
        const shown = laidOut().filter(item => item.visible).sort((a, b) => a.x - b.x);
        for (let i = 1; i < shown.length; i++)
            verify(endOf(shown[i - 1]) <= shown[i].x, `${what}: ${shown[i - 1].objectName} runs into ${shown[i].objectName}`);
    }

    // The widths of the controls left in the bar, "more" and the gaps between them.
    function rowWidth(items: var): real {
        return items.reduce((sum, item) => sum + item.width, 0) + bar.gap * (items.length - 1);
    }

    // A bar that holds the controls above priority 0 and "more", but none of those below: they wait in "more".
    function widthHoldingNoControlOfPriorityZero(): real {
        return rowWidth(["back", "pause", "messages", "theme"].map(named)) + bar.gap + bar.more.implicitWidth + 2 * bar.padding;
    }

    function test_a_control_is_at_least_48_square_in_either_density() {
        for (const density of ["compact", "comfortable"]) {
            Prefs.density = density;
            const control = createTemporaryObject(buttonComponent, testCase);
            const box = findChild(control, "box");
            compare(box.height, Geometry.appBarControl, density);
            verify(box.width >= Geometry.appBarControl, density);
            compare(control.height, Geometry.appBarControl);
            control.icon = "";
            control.text = "a";
            compare(box.width, Geometry.appBarControl, `a short word keeps the minimum width (${density})`);
        }
    }

    function test_a_control_is_a_glyph_and_a_word_inside_its_padding() {
        const control = createTemporaryObject(buttonComponent, testCase);
        const glyph = findChild(control, "glyph");
        const label = findChild(control, "label");
        compare(glyph.x, Geometry.appBarControlPadding);
        compare(glyph.size, Geometry.appBarGlyph);
        compare(label.x, Geometry.appBarControlPadding + Geometry.appBarGlyph + Geometry.appBarControlGap);
        compare(findChild(control, "box").width, Math.ceil(label.x + label.implicitWidth + Geometry.appBarControlPadding), "whole pixels");
        compare(label.font.pixelSize, Tokens.fontSizeXs);
        compare(label.font.weight, Tokens.fontWeightSemibold);
        compare(label.color, Tokens.color.textPrimary);
        compare(control.Accessible.name, "back");
    }

    function test_a_count_follows_the_word_in_tabular_figures_and_none_shows_at_zero() {
        const control = createTemporaryObject(buttonComponent, testCase);
        const label = findChild(control, "label");
        const count = findChild(control, "count");
        const box = findChild(control, "box");
        const width = box.width;
        verify(!count.visible);
        compare(count.implicitWidth, 0);
        compare(control.words, "back");
        control.count = 3;
        verify(count.visible);
        compare(count.text, " 3");
        compare(count.x, label.x + label.implicitWidth);
        compare(count.font.features["tnum"], 1);
        compare(count.font.weight, Tokens.fontWeightSemibold);
        compare(box.width, Math.ceil(label.x + label.implicitWidth + count.implicitWidth + Geometry.appBarControlPadding));
        verify(box.width > width);
        compare(control.Accessible.name, "back 3");
    }

    function test_a_new_count_peeks_in_the_old_one_leaving_upwards_while_the_new_one_rises_from_below() {
        Prefs.motion = "on";
        const control = createTemporaryObject(buttonComponent, testCase, { count: 3 });
        const count = findChild(control, "count");
        const ghost = findChild(control, "ghost");
        const peek = findChild(control, "peek");
        const run = findChild(control, "peekRun");
        verify(!ghost.visible, "the first count is no news");
        control.count = 4;
        verify(run.running);
        compare(run.duration, Tokens.durationModerate);
        compare(ghost.text, " 3");
        compare(count.text, " 4");
        run.pause();
        peek.phase = 0.1;
        compare(count.opacity, 0, "the new one waits 0.2 ×");
        verify(ghost.opacity > 0 && ghost.opacity < 1);
        verify(ghost.transform[0].y < 0, "the old one moves up");
        peek.phase = 0.6;
        compare(ghost.opacity, 0, "gone after 0.6 ×");
        compare(ghost.transform[0].y, -Tokens.peekTravel * ghost.height);
        verify(count.opacity > 0 && count.transform[0].y > 0, "the new one rises from below");
        peek.phase = 1;
        compare(count.opacity, 1);
        compare(count.transform[0].y, 0);
    }

    function test_under_reduced_motion_a_new_count_stands_at_once() {
        Prefs.motion = "off";
        const control = createTemporaryObject(buttonComponent, testCase, { count: 1 });
        control.count = 2;
        tryVerify(() => !findChild(control, "peekRun").running);
        compare(findChild(control, "count").opacity, 1);
        verify(!findChild(control, "ghost").visible);
    }

    function test_as_a_count_changes_again_after_a_finished_peek_the_old_one_stands_before_anything_moves() {
        Prefs.motion = "on";
        const control = createTemporaryObject(buttonComponent, testCase, { count: 3 });
        control.count = 4;
        tryVerify(() => !findChild(control, "peekRun").running, Tokens.durationModerate * 3);
        control.count = 5;
        compare(findChild(control, "peek").phase, 0, "nothing has moved yet");
        compare(findChild(control, "ghost").opacity, 1);
        compare(findChild(control, "ghost").text, " 4");
        compare(findChild(control, "count").opacity, 0);
    }

    // In one window a count below a tile with news at once peeks after the tile; the shell's bar is a window of its own
    // and so counts alone.
    function test_a_count_with_news_at_once_as_a_tile_above_it_peeks_duration_greet_after_the_tile() {
        const tile = createTemporaryQmlObject(`import QtQuick
            import Rekta
            Tile { x: 100; y: 100; Stat { objectName: "stat"; value: "3"; label: "unread" } }`, testCase);
        const control = createTemporaryObject(buttonComponent, testCase, { count: 3, y: 600 });
        waitForRendering(control);
        control.count = 4;
        tile.news("peek", () => findChild(tile, "stat").value = "4");
        tryCompare(control, "peekWait", Tokens.durationGreet);
        compare(findChild(tile, "news").wait, 0, "the tile above goes first");
        const run = findChild(control, "peekRun");
        verify(run.running);
        compare(run.animations[0].duration, Tokens.durationGreet, "its wait comes before its motion");
        compare(run.duration, Tokens.durationModerate, "the peek itself keeps its time");
        compare(findChild(control, "peek").phase, 0, "the old count stands while it waits");
        compare(findChild(control, "ghost").opacity, 1);
    }

    // In the shell a frame can come between the change and its step, and Qt restarts a running group for a changed
    // pause only before its first tick.
    function test_a_count_s_peek_that_has_moved_a_tick_when_its_step_comes_stands_again_and_runs_its_whole_time_after_the_step() {
        Prefs.motion = "on";
        const ticks = Glide.ticks(testCase);
        const control = createTemporaryObject(buttonComponent, testCase, { count: 3 });
        waitForRendering(control);
        control.count = 4;
        tryVerify(() => findChild(control, "peek").phase > 0, 500, "a tick moved it");
        const phases = Glide.record(findChild(control, "peek"), "phase");
        const since = Date.now();
        control.waitFor(Tokens.durationGreet);
        compare(findChild(control, "peek").phase, 0, "the old count stands again");
        compare(findChild(control, "ghost").opacity, 1);
        compare(findChild(control, "count").opacity, 0);
        tryVerify(() => !findChild(control, "peekRun").running, Tokens.durationModerate * 3);
        // Still for its step, then linear over duration-moderate.
        const whole = Tokens.durationGreet + Tokens.durationModerate;
        const heldThenLinear = { valueForProgress: share => Math.max(0, (share * whole - Tokens.durationGreet) / Tokens.durationModerate) };
        const stray = Glide.strayOf([{ steps: phases, from: 0, to: 1 }], whole, heldThenLinear, since, ticks);
        verify(stray < 0.06, `held for its step, then its whole time, off by ${stray}`);
    }

    function test_changed_again_after_it_waited_last_time_a_count_s_peek_starts_with_no_wait_of_its_own() {
        Prefs.motion = "on";
        const tile = createTemporaryQmlObject(`import QtQuick
            import Rekta
            Tile { x: 100; y: 100; Stat { objectName: "stat"; value: "3"; label: "unread" } }`, testCase);
        const control = createTemporaryObject(buttonComponent, testCase, { count: 3, y: 600 });
        waitForRendering(control);
        control.count = 4;
        tile.news("peek", () => findChild(tile, "stat").value = "4");
        tryCompare(control, "peekWait", Tokens.durationGreet);
        tryVerify(() => !findChild(control, "peekRun").running, Tokens.durationModerate * 3);
        control.count = 5;
        compare(control.peekWait, 0, "the change itself waits nothing");
        compare(findChild(control, "peekRun").animations[0].duration, 0, "no pause of the last time before its motion");
    }

    // Where the face of `control` stands: how far above or below its place, and how much of it shows.
    function checkFace(control: Item, lift: real, message: string) {
        const face = findChild(control, "face");
        fuzzyCompare(face.transform[0].y, 0.4 * face.lineHeight * lift, 0.001, `${message}: its place`);
        fuzzyCompare(face.opacity, 1 - Math.abs(lift), 0.001, `${message}: how much shows`);
    }

    // The steps of the face's way that `turn` starts, held against its curve and its time.
    function strayOfWay(control: Item, turn: var, from: real, to: real, time: real, curve: easingCurve): real {
        const ticks = Glide.ticks(testCase);
        const steps = Glide.record(findChild(control, "giveWay"), "lift");
        const since = Date.now();
        turn();
        tryVerify(() => !findChild(control, "giveWayRun").running, 2000);
        return Glide.strayOf([{ steps, from, to }], time, curve, since, ticks);
    }

    function test_away_the_face_leaves_upwards_over_duration_short_on_ease_out_and_the_width_stays() {
        Prefs.motion = "on";
        const control = createTemporaryObject(buttonComponent, testCase, { count: 3 });
        waitForRendering(control);
        const width = control.width;
        const stray = strayOfWay(control, () => control.away = true, 0, -1, 250, easeOut);
        compare(findChild(control, "giveWayRun").duration, 250);
        verify(stray < 0.08, `off by ${stray}`);
        checkFace(control, -1, "gone");
        compare(findChild(control, "face").lineHeight, Geometry.appBarGlyph, "the line of a glyph and a word");
        compare(control.width, width);
        compare(findChild(control, "box").width, width);
    }

    function test_back_the_face_rises_from_below_over_duration_short_on_the_landing_curve() {
        Prefs.motion = "on";
        const control = createTemporaryObject(buttonComponent, testCase, { count: 3 });
        waitForRendering(control);
        control.away = true;
        findChild(control, "giveWayRun").complete();
        const stray = strayOfWay(control, () => {
            control.away = false;
            checkFace(control, 1, "it starts below, unseen");
        }, 1, 0, 250, landing);
        compare(findChild(control, "giveWayRun").duration, 250);
        verify(stray < 0.08, `off by ${stray}`);
        checkFace(control, 0, "back in its place");
    }

    function test_turned_round_midway_the_face_goes_on_from_where_it_stands() {
        Prefs.motion = "on";
        const control = createTemporaryObject(buttonComponent, testCase, { count: 3 });
        const giveWay = findChild(control, "giveWay");
        control.away = true;
        tryVerify(() => giveWay.lift < -0.2, 1000);
        const seen = giveWay.lift;
        verify(seen > -1, "still in sight");
        control.away = false;
        checkFace(control, seen, "no jump as it turns round");
        const steps = Glide.record(giveWay, "lift");
        tryVerify(() => !findChild(control, "giveWayRun").running, 2000);
        verify(steps.every(step => step.value >= seen && step.value <= 0), "straight back into its place");
        compare(giveWay.lift, 0);
    }

    function test_away_a_control_takes_no_press_and_back_it_does_again() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 40 });
        const clicked = createTemporaryObject(spy, testCase, { target: control });
        control.away = true;
        mouseClick(control, 10, 10);
        control.forceActiveFocus();
        keyClick(Qt.Key_Space);
        compare(clicked.count, 0);
        control.away = false;
        mouseClick(control, 10, 10);
        compare(clicked.count, 1);
    }

    function test_a_count_that_changes_while_away_comes_back_with_the_face_without_a_peek() {
        Prefs.motion = "on";
        const control = createTemporaryObject(buttonComponent, testCase, { count: 9 });
        control.away = true;
        control.count = 10;
        verify(!findChild(control, "peekRun").running);
        verify(!findChild(control, "ghost").visible);
        control.away = false;
        compare(findChild(control, "count").text, " 10", "the new count comes in with the face");
        compare(findChild(control, "count").opacity, 1);
        compare(control.Accessible.name, "back 10");
    }

    function test_under_reduced_motion_the_face_goes_and_comes_back_at_once() {
        Prefs.motion = "off";
        const control = createTemporaryObject(buttonComponent, testCase, { count: 1 });
        const face = findChild(control, "face");
        control.away = true;
        verify(!findChild(control, "giveWayRun").running);
        compare(face.opacity, 0);
        control.away = false;
        checkFace(control, 0, "back");
    }

    function test_hover_and_press_lay_the_hover_colour_under_the_control() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 40 });
        const press = findChild(control, "press");
        compare(press.opacity, 0);
        compare(press.color, Tokens.color.hover);
        compare(press.radius, 0);
        mousePress(control, 10, 10);
        tryCompare(press, "opacity", 1);
        mouseRelease(control, 10, 10);
    }

    // The pointer rests on no control, so no hover tint stands in for the open state.
    function restPointerAway() {
        mouseMove(testCase, 1, 1);
        verify(!controls().concat([bar.more]).some(control => control.hovered), "nothing is hovered");
    }

    function test_while_its_surface_is_open_a_control_holds_the_press_tint_and_lets_it_go_once_it_has_closed() {
        makeScene({});
        restPointerAway();
        const control = named("in the background");
        const press = findChild(control, "press");
        compare(press.opacity, 0);
        control.click();
        verify(control.opens.open);
        tryVerify(() => press.opacity === 1, 1000, "held while the surface is open");
        compare(findChild(named("pause"), "press").opacity, 0, "a control that opened nothing stays clear");
        control.click();
        verify(!control.opens.open);
        tryVerify(() => press.opacity === 0, 1000, "let go once it has closed");
    }

    function test_the_open_state_s_tint_comes_and_goes_over_duration_short_with_ease_base() {
        Prefs.motion = "on";
        makeScene({});
        restPointerAway();
        const control = named("in the background");
        const press = findChild(control, "press");
        for (const [way, from, to] of [["comes", 0, 1], ["goes", 1, 0]]) {
            const ticks = Glide.ticks(testCase);
            const steps = Glide.record(press, "opacity");
            const since = Date.now();
            control.click();
            compare(press.opacity, from, `it ${way}, not at once`);
            tryVerify(() => press.opacity === to, 1000);
            const stray = Glide.strayOf([{ steps, from, to }], Tokens.durationShort, easeBase, since, ticks);
            verify(stray < 0.06, `it ${way} over duration-short along ease-base, off by ${stray}`);
        }
    }

    function test_under_reduced_motion_the_open_state_s_tint_stands_and_goes_at_once() {
        Prefs.motion = "off";
        makeScene({});
        restPointerAway();
        const control = named("in the background");
        const press = findChild(control, "press");
        control.click();
        compare(press.opacity, 1, "stands at once");
        control.click();
        compare(press.opacity, 0, "gone at once");
    }

    function test_a_control_says_it_is_expanded_while_its_surface_is_open_and_one_that_opens_none_is_not_expandable() {
        makeScene({});
        const control = named("in the background");
        if (!("expanded" in control.Accessible))
            skip("this Qt has no Accessible.expanded");
        verify(control.Accessible.expandable, "it opens a surface of its own");
        verify(!control.Accessible.expanded, "closed, it is collapsed");
        control.click();
        verify(control.Accessible.expanded, "open, it is expanded");
        control.click();
        verify(!control.Accessible.expanded, "closed again, collapsed again");
        verify(!named("pause").Accessible.expandable, "a control that opens nothing");
        verify(!named("pause").Accessible.expanded);
    }

    function test_a_control_set_expanded_by_its_host_holds_the_tint_and_says_so_without_a_surface_of_its_own() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 40, expandable: true });
        mouseMove(testCase, 1, 1);
        const press = findChild(control, "press");
        control.expanded = true;
        tryVerify(() => press.opacity === 1, 1000, "as the side panel holds its opener's tint");
        if ("expanded" in control.Accessible) {
            verify(control.Accessible.expandable);
            verify(control.Accessible.expanded);
        }
        control.expanded = false;
        tryVerify(() => press.opacity === 0, 1000);
    }

    function test_more_holds_the_press_tint_while_its_menu_is_open_and_says_it_is_expanded() {
        makeScene({ barWidth: 760 });
        settle();
        restPointerAway();
        const press = findChild(bar.more, "press");
        bar.more.click();
        verify(bar.menu.open);
        tryVerify(() => press.opacity === 1, 1000, "held while its menu is open");
        if ("expanded" in bar.more.Accessible)
            verify(bar.more.Accessible.expanded);
        bar.more.click();
        verify(!bar.menu.open);
        tryVerify(() => press.opacity === 0, 1000, "let go once it has closed");
    }

    // Which control holds the open state when the opener waits in "more" is for Rekta to say; until then "more" holds it
    // only for its own menu.
    function test_while_the_surface_of_a_control_moved_into_more_is_open_more_holds_no_tint_and_is_not_expanded() {
        makeScene({ barWidth: 760 });
        scene.barWidth = widthHoldingNoControlOfPriorityZero();
        settle();
        restPointerAway();
        const moved = named("in the background");
        verify(moved.overflowed, "it waits in more");
        verify(bar.more.surfaces.includes(moved.opens), "its surface opens at more");
        const press = findChild(bar.more, "press");
        const steps = Glide.record(press, "opacity");
        moved.click();
        verify(moved.opens.open);
        verify(!bar.more.expanded);
        if ("expanded" in bar.more.Accessible)
            verify(!bar.more.Accessible.expanded);
        wait(Tokens.durationShort + 50);
        compare(steps.length, 0, "no tint comes");
        compare(press.opacity, 0);
        moved.click();
    }

    function test_a_disabled_control_holds_no_tint_even_while_set_expanded() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 40, expandable: true, disabledReason: "comes with the panel" });
        mouseMove(testCase, 1, 1);
        const press = findChild(control, "press");
        const steps = Glide.record(press, "opacity");
        control.expanded = true;
        wait(Tokens.durationShort + 50);
        compare(steps.length, 0, "nothing comes");
        compare(press.opacity, 0);
    }

    function test_space_and_enter_press_a_control_and_a_click_gives_no_focus() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 40 });
        const clicked = createTemporaryObject(spy, testCase, { target: control });
        mouseClick(control, 10, 10);
        compare(clicked.count, 1);
        verify(!control.activeFocus);
        verify(control.activeFocusOnTab);
        KeyboardHand.led();
        control.forceActiveFocus();
        verify(findChild(control, "box").children.some(child => child instanceof FocusRing && child.visible));
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Return);
        compare(clicked.count, 3);
    }

    function test_a_disabled_control_stays_focusable_is_read_with_its_reason_and_does_not_act() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 40, disabledReason: "comes with the palette" });
        const clicked = createTemporaryObject(spy, testCase, { target: control });
        compare(control.implicitWidth, findChild(control, "box").width, "no reason beside it");
        compare(control.Accessible.description, "comes with the palette");
        compare(findChild(control, "label").color, Tokens.color.disabled);
        mousePress(control, 10, 10);
        wait(Tokens.durationShort + 50);
        compare(findChild(control, "press").opacity, 0, "no press colour on a disabled control");
        mouseRelease(control, 10, 10);
        control.forceActiveFocus();
        verify(control.activeFocus);
        keyClick(Qt.Key_Space);
        compare(clicked.count, 0);
    }

    function test_a_disabled_control_s_reason_is_its_tooltip() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 200, disabledReason: "comes with the palette" });
        const box = findChild(control, "box");
        mouseMove(testCase, 5, 5);
        mouseMove(box);
        compare(Tips.target, null, "not before tip-delay");
        tryCompare(Tips, "target", box, Tokens.durationTipDelay * 2);
        compare(Tips.text, "comes with the palette");
        mousePress(box);
        compare(Tips.target, null, "a press hides it");
        mouseRelease(box);
        mouseMove(testCase, 5, 5);
        control.forceActiveFocus();
        compare(Tips.target, box, "keyboard focus shows it at once");
        control.focus = false;
        compare(Tips.target, null, "and the focus leaving hides it");
        control.disabledReason = "";
        control.forceActiveFocus();
        compare(Tips.target, null, "a control that can act has no tip");
    }

    function test_a_finger_tap_on_a_disabled_control_shows_its_reason_at_once_and_it_stays_until_the_next_press() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 200, disabledReason: "comes with the palette" });
        const box = findChild(control, "box");
        touchEvent(box).press(0, box, 10, 10).commit();
        compare(Tips.target, null, "not on the press");
        touchEvent(box).release(0, box, 10, 10).commit();
        compare(Tips.target, box, "at once on the tap");
        compare(Tips.text, "comes with the palette");
        waitForRendering(testCase);
        compare(Tips.target, box, "it stands after the finger left");
        touchEvent(box).press(0, box, 10, 10).commit();
        compare(Tips.target, null, "the next press hides it");
        touchEvent(box).release(0, box, 10, 10).commit();
        compare(Tips.target, box, "and the next tap shows it again");
    }

    function test_a_mouse_click_on_a_disabled_control_leaves_no_tip_right_after() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 200, disabledReason: "comes with the palette" });
        const box = findChild(control, "box");
        mouseMove(testCase, 5, 5);
        mouseClick(box);
        compare(Tips.target, null);
    }

    function test_a_tapped_tip_ignores_its_control_reporting_leaving_until_a_press_hides_it() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 200, disabledReason: "comes with the palette" });
        const box = findChild(control, "box");
        Tips.showTapped(box, "comes with the palette");
        Tips.leave(box);
        compare(Tips.target, box);
        Tips.hide();
        Tips.show(box, "again");
        Tips.leave(box);
        compare(Tips.target, null, "a tip shown another way still leaves");
    }

    function test_a_tapped_tip_gives_way_to_the_next_control_s_tip_which_leaves_with_its_control() {
        const tapped = findChild(createTemporaryObject(buttonComponent, testCase, { x: 40, y: 200, disabledReason: "one" }), "box");
        const other = findChild(createTemporaryObject(buttonComponent, testCase, { x: 140, y: 200, disabledReason: "two" }), "box");
        Tips.showTapped(tapped, "one");
        Tips.rest(other, "two");
        compare(Tips.target, other, "the pointer moving on shows the next tip at once");
        Tips.leave(other);
        compare(Tips.target, null);
    }

    function test_a_press_ends_the_standing_of_a_tapped_tip_for_the_next_resting_pointer() {
        const tapped = findChild(createTemporaryObject(buttonComponent, testCase, { x: 40, y: 200, disabledReason: "one" }), "box");
        const other = findChild(createTemporaryObject(buttonComponent, testCase, { x: 140, y: 200, disabledReason: "two" }), "box");
        Tips.showTapped(tapped, "one");
        Tips.hide();
        Tips.hiddenAt = -Infinity;
        Tips.rest(other, "two");
        compare(Tips.delay.running, true, "the next one waits for tip-delay");
        Tips.leave(other);
        tryCompare(Tips.delay, "running", false);
        compare(Tips.target, null, "and leaving before tip-delay shows none");
    }

    function test_a_tapped_tip_whose_control_is_destroyed_does_not_make_the_next_control_s_tip_stand() {
        const gone = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 200, disabledReason: "one" });
        const other = findChild(createTemporaryObject(buttonComponent, testCase, { x: 140, y: 200, disabledReason: "two" }), "box");
        Tips.showTapped(findChild(gone, "box"), "one");
        gone.destroy();
        tryCompare(Tips, "target", null);
        Tips.rest(other, "two");
        compare(Tips.delay.running, true);
        Tips.leave(other);
        tryCompare(Tips.delay, "running", false);
        compare(Tips.target, null, "leaving before tip-delay shows none");
    }

    function test_a_finger_tap_on_a_control_that_can_act_shows_no_tip() {
        const control = createTemporaryObject(buttonComponent, testCase, { x: 40, y: 200 });
        const box = findChild(control, "box");
        touchEvent(box).press(0, box, 10, 10).commit();
        touchEvent(box).release(0, box, 10, 10).commit();
        compare(Tips.target, null);
    }

    function test_a_press_anywhere_on_the_bar_hides_a_tip_and_reaches_what_it_lands_on() {
        makeScene({});
        const middle = named("middle");
        const box = findChild(named("messages"), "box");
        const tapped = createTemporaryObject(spy, testCase, { target: middle, signalName: "tapped" });
        mouseMove(testCase, 5, 5);
        mouseMove(box);
        tryCompare(Tips, "target", box, Tokens.durationTipDelay * 2, "a pointer resting on a control still shows its tip");
        mouseMove(testCase, 5, 5);
        named("messages").forceActiveFocus();
        compare(Tips.target, box);
        mousePress(middle);
        compare(Tips.target, null, "a press on the middle hides it");
        mouseRelease(middle);
        compare(tapped.count, 1, "and the middle takes the tap");
    }

    function test_a_control_s_tooltip_rises_above_it_and_stays_inside_the_window() {
        makeScene({});
        const messages = findChild(named("messages"), "box");
        const at = messages.mapToItem(bar, 0, 0);
        const place = bar.tipPlace(messages, Qt.size(120, 24));
        compare(place.side, "above");
        compare(place.y, at.y - Tokens.tipGap - 24, "tip-gap above the control, past the bar's top edge");
        compare(place.x, Math.round(at.x + messages.width / 2 - 60), "centred over it");
        const last = findChild(named("controls"), "box");
        compare(bar.tipPlace(last, Qt.size(300, 24)).x, bar.width - 300 - Tokens.spaceM, "space-m from the window's side");
    }

    function test_away_the_bar_slides_down_out_of_sight_with_ease_out() {
        Prefs.motion = "on";
        makeScene({});
        const slide = findChild(bar, "slide");
        bar.away = true;
        verify(bar.sliding);
        tryCompare(bar, "sliding", false, Tokens.durationShort * 4);
        compare(bar.transform[0].y, bar.height);
        slide.entry = 0.25;
        compare(bar.transform[0].y, 0.75 * bar.height);
        slide.entry = 1;
        const stray = Glide.strayOnWay(testCase, slide, "entry", slide.leave, 0, Tokens.durationShort, easeOut);
        verify(stray < 0.03, `over duration-short, strays ${stray}`);
    }

    function test_back_from_away_the_bar_arrives_on_ease_landing_over_duration_moderate() {
        Prefs.motion = "on";
        makeScene({});
        bar.away = true;
        tryCompare(bar, "sliding", false, Tokens.durationShort * 4);
        const stray = Glide.strayOnWay(testCase, findChild(bar, "slide"), "entry", () => (bar.away = false), 1, Tokens.durationModerate, landing);
        verify(stray < 0.03, `strays ${stray}`);
        verify(!bar.sliding);
        compare(bar.transform[0].y, 0);
    }

    // The host keeps the bar's window by `sliding`: were it to end for a moment, the window would go and come anew.
    function test_a_bar_called_back_as_it_slides_away_turns_round_where_it_stands_and_slides_all_along() {
        Prefs.motion = "on";
        makeScene({});
        const slide = findChild(bar, "slide");
        const gaps = [];
        bar.slidingChanged.connect(() => gaps.push(bar.sliding));
        bar.away = true;
        slide.halt();
        slide.entry = 0.6;
        const stray = Glide.strayOnWay(testCase, slide, "entry", () => (bar.away = false), 1, 0.4 * Tokens.durationModerate, landing);
        verify(stray < 0.03, `strays ${stray}`);
        compare(gaps, [true, false]);
    }

    function test_a_bar_made_away_starts_out_of_sight() {
        Prefs.motion = "on";
        const made = createTemporaryObject(awayBarComponent, testCase);
        verify(!made.sliding);
        compare(made.transform[0].y, made.height);
    }

    function test_under_reduced_motion_the_bar_goes_and_comes_back_at_once() {
        Prefs.motion = "off";
        makeScene({});
        bar.away = true;
        compare(bar.transform[0].y, bar.height);
        verify(!bar.sliding);
        bar.away = false;
        compare(bar.transform[0].y, 0);
    }

    function test_the_bar_is_glass_at_the_app_bar_height_with_no_edge() {
        makeScene({});
        compare(bar.height, Tokens.appbarHeight);
        compare(bar.color, Tokens.color.glass);
        verify(!named("edge").visible, "the blur parts glass from the page");
        for (const control of controls())
            compare(control.y, (Tokens.appbarHeight - Geometry.appBarControl) / 2);
    }

    function edgeUnder(setting: string): var {
        Prefs.contrast = "system";
        Prefs.transparency = "system";
        Prefs.ground = "normal";
        Prefs.theme = "dark";
        if (setting === "more contrast")
            Prefs.contrast = "more";
        if (setting === "less transparency")
            Prefs.transparency = "reduce";
        if (setting === "black ground")
            Prefs.ground = "black";
        makeScene({});
        return named("edge");
    }

    function test_under_more_contrast_less_transparency_and_the_black_ground_the_bar_has_a_1px_edge_inside_its_top_in_text_contrast_low() {
        for (const setting of ["more contrast", "less transparency", "black ground"]) {
            const edge = edgeUnder(setting);
            verify(edge.visible, setting);
            compare(edge.y, 0, setting);
            compare(edge.height, Geometry.hairline, setting);
            compare(edge.width, bar.width, setting);
            compare(edge.color, Tokens.color.textContrastLow, setting);
            compare(bar.height, Tokens.appbarHeight, `: no shift`);
        }
    }

    function test_the_black_ground_under_a_light_theme_keeps_the_bar_without_an_edge() {
        Prefs.theme = "light";
        Prefs.ground = "black";
        makeScene({});
        verify(!named("edge").visible);
    }

    function test_the_bar_centres_its_items_again_when_its_height_changes() {
        makeScene({});
        bar.height = 0;
        named("pause").text = "pause all";
        bar.height = Tokens.appbarHeight;
        for (const item of controls().concat(named("middle")))
            compare(item.y, Math.round((Tokens.appbarHeight - item.height) / 2), item.objectName);
    }

    function test_the_bar_takes_space_m_padding_when_compact_and_space_xl_sideways() {
        makeScene({ barWidth: 700 });
        compare(bar.padding, Tokens.spaceM);
        scene.barWidth = 760;
        compare(bar.padding, Tokens.spaceXl);
        scene.viewportHeight = 480;
        compare(bar.padding, Tokens.spaceM, "a short viewport is compact");
    }

    function test_with_room_every_control_stays_and_more_is_hidden() {
        makeScene({});
        verify(controls().every(control => control.visible));
        verify(!bar.more.visible);
        compare(named("back").x, bar.padding);
        compare(endOf(named("controls")), bar.width - bar.padding, "the controls after the middle stand at the end");
        compare(named("middle").x, endOf(named("back")) + bar.gap);
        compare(endOf(named("middle")), named("pause").x - bar.gap);
    }

    function test_at_760px_controls_move_into_more_least_important_first() {
        makeScene({ barWidth: 760 });
        const moved = controls().filter(control => control.overflowed);
        const staying = controls().filter(control => !control.overflowed);
        verify(moved.length > 0);
        verify(bar.more.visible);
        const all = controls();
        for (const gone of moved) {
            for (const kept of staying)
                verify(gone.priority < kept.priority || (gone.priority === kept.priority && all.indexOf(gone) > all.indexOf(kept)), `${gone.text} moved before ${kept.text}`);
        }
        verify(rowWidth(staying.concat(bar.more)) <= bar.width - 2 * bar.padding, "what stays fits");
        const lastMoved = moved.reduce((most, control) => control.priority > most.priority ? control : most);
        verify(rowWidth(staying.concat(lastMoved, bar.more)) > bar.width - 2 * bar.padding, "no control moved that would have fit");
        compare(endOf(bar.more), bar.width - bar.padding, "more ends the bar");
    }

    function test_more_is_the_german_word_as_its_text_and_accessible_name() {
        makeScene({ barWidth: 760 });
        compare(bar.more.text, "mehr");
        compare(bar.more.Accessible.name, "mehr");
    }

    function test_more_repeats_the_moved_controls_words_in_their_order_and_nothing_disappears() {
        for (const width of [760, 500, 360]) {
            makeScene({ barWidth: width });
            mouseClick(bar.more, 10, 10);
            verify(bar.menu.open);
            const rows = bar.menu.items();
            const moved = controls().filter(control => control.overflowed);
            compare(rows.map(row => row.text), moved.map(control => control.text), `${width}px`);
            for (const control of controls())
                verify(control.visible !== control.overflowed, `${control.text} is in the bar or in more at ${width}px`);
            bar.menu.close(false);
        }
    }

    function test_a_moved_control_keeps_its_reason_and_choosing_it_in_more_presses_it() {
        makeScene({ barWidth: 360 });
        mouseClick(bar.more, 10, 10);
        const rows = bar.menu.items();
        const messages = rows.find(row => row.text === "messages");
        compare(messages.label, "messages (comes with the panel)");
        verify(messages.disabled);
        const row = rows.find(row => !row.disabled);
        const clicked = createTemporaryObject(spy, testCase, { target: named(row.text) });
        bar.menu.choose(messages);
        verify(bar.menu.open, "a disabled one does nothing");
        bar.menu.choose(row);
        compare(clicked.count, 1);
        verify(!bar.menu.open);
    }

    function test_more_opens_its_menu_above_itself_at_the_trailing_edge() {
        makeScene({ barWidth: 760 });
        mouseClick(bar.more, 10, 10);
        const menu = bar.menu;
        compare(menu.side, "above");
        compare(menu.y + menu.height, bar.more.y - Tokens.spaceXs, "space-xs above more");
        compare(menu.x + menu.width, endOf(bar.more), "flush with the trailing edge of more");
        mouseClick(bar.more, 10, 10);
        verify(!menu.open, "more closes it again");
    }

    // The first size up to `largest` whose place beside `control` leaves `span`, as words; "" when none does.
    function leavingSpan(control: Item, largest: size, align: string, span: rect): string {
        for (let width = Geometry.floatMinWidth; width <= largest.width; width += 16) {
            for (let height = 1; height <= largest.height; height += 32) {
                const place = bar.floatPlace(control, Qt.size(width, height), align);
                if (place.x < span.x || place.y < span.y || place.x + width > span.x + span.width || place.y + height > span.y + span.height)
                    return `${width}×${height} at ${place.x},${place.y}`;
            }
        }
        return "";
    }

    Component {
        id: standInComponent

        // A control anywhere along the bar.
        Item {
            width: 100
            height: 48
        }
    }

    function test_every_place_a_surface_up_to_the_largest_can_take_lies_within_its_float_span() {
        makeScene({ withCentreOpener: true });
        const largest = Qt.size(Geometry.floatMaxSize, Geometry.floatMaxSize);
        const standIns = [];
        for (let x = 0; x <= bar.width - 100; x += 50)
            standIns.push(createTemporaryObject(standInComponent, testCase, { objectName: `stand-in at ${x}`, x }));
        const cases = controls().concat(standIns).map(control => [control, "start"]).concat([[named("centre opener"), "centre"]], standIns.map(control => [control, "centre"]));
        for (const [control, align] of cases) {
            const span = bar.floatSpan(control, largest, align);
            compare(leavingSpan(control, largest, align, span), "", `${control.objectName} ${align}: within ${span}`);
            verify(span.width < 2 * largest.width, `${control.objectName}: narrower than two of the largest surface`);
        }
    }

    // The compositor dismisses the menu's popup on a press outside it, before that press reaches the bar or while it is held.
    function test_a_press_on_more_while_its_menu_is_open_closes_it_also_when_the_press_has_dismissed_the_popup() {
        makeScene({ barWidth: 760 });
        const menu = bar.menu;
        for (const order of ["before the press", "while it is held"]) {
            mouseClick(bar.more, 10, 10);
            verify(menu.open, order);
            if (order === "before the press")
                menu.popupClosed(true);
            mousePress(bar.more, 10, 10);
            if (order === "while it is held")
                menu.popupClosed(true);
            tryVerify(() => !menu.open, 1000, `dismissed ${order}: it closes`);
            mouseRelease(bar.more, 10, 10);
            verify(!menu.open, `dismissed ${order}: the release does not open it again`);
        }
    }

    // While its surface waits unseen no popup lies over the bar, and the bar sees the press on the control first.
    function test_a_press_on_the_control_that_opened_a_surface_the_bar_sees_first_is_its_second_press() {
        makeScene({ barWidth: 760 });
        const menu = bar.menu;
        const seen = [];
        menu.closedFor.connect(reason => seen.push(reason));
        mouseClick(bar.more, 10, 10);
        verify(menu.open);
        mousePress(bar.more, 10, 10);
        tryVerify(() => !menu.open, 1000, "it closes as the press lands");
        mouseRelease(bar.more, 10, 10);
        verify(!menu.open, "the release opens nothing");
        compare(seen.join(), "second-press");
    }

    function test_the_menu_of_more_names_each_way_it_was_closed() {
        makeScene({ barWidth: 760 });
        const menu = bar.menu;
        const seen = [];
        menu.closedFor.connect(reason => seen.push(reason));
        mouseClick(bar.more, 10, 10);
        mouseClick(bar.more, 10, 10);
        mouseClick(bar.more, 10, 10);
        keyClick(Qt.Key_Escape);
        mouseClick(bar.more, 10, 10);
        const spot = Qt.point(endOf(named("back")) + Tokens.spaceM, bar.height / 2);
        mouseClick(bar, spot.x, spot.y);
        tryVerify(() => seen.length === 3, 1000, seen.join());
        compare(seen.join(), "second-press,escape,press-on-bar");
    }

    function test_a_press_on_more_after_the_popup_closed_the_menu_leaves_no_reason_for_the_next_close() {
        makeScene({ barWidth: 760 });
        const menu = bar.menu;
        const seen = [];
        menu.closedFor.connect(reason => seen.push(reason));
        mouseClick(bar.more, 10, 10);
        menu.dismiss("press-outside");
        mousePress(bar.more, 10, 10);
        tryVerify(() => !menu.open);
        mouseRelease(bar.more, 10, 10);
        mouseClick(bar.more, 10, 10);
        verify(menu.open);
        menu.open = false;
        compare(seen.join(), "press-outside,other");
    }

    function test_a_press_on_another_control_while_the_menu_of_more_is_open_closes_the_menu_and_presses_that_control() {
        makeScene({ barWidth: 760 });
        const back = named("back");
        verify(back.visible);
        const clicked = createTemporaryObject(spy, testCase, { target: back });
        mouseClick(bar.more, 10, 10);
        mouseClick(back, 10, 10);
        compare(clicked.count, 1);
        tryVerify(() => !bar.menu.open, 1000, "the menu closes");
    }

    function test_a_press_on_an_empty_part_of_the_bar_closes_the_menu_of_more() {
        makeScene({ barWidth: 760 });
        const spot = Qt.point(bar.padding / 2, bar.height / 2);
        verify(!controls().concat([bar.more]).some(control => control.visible && control.contains(control.mapFromItem(bar, spot))), "nothing stands there");
        mouseClick(bar.more, 10, 10);
        verify(bar.menu.open);
        mouseClick(bar, spot.x, spot.y);
        tryVerify(() => !bar.menu.open, 1000, "it closes");
    }

    function test_a_press_on_an_empty_part_of_the_bar_closes_what_the_centre_opened() {
        makeScene({ withCentreOpener: true });
        const opener = named("centre opener");
        compare(bar.centre, opener);
        const spot = Qt.point(bar.width - 1, bar.height / 2);
        verify(!controls().concat([bar.more, opener]).some(control => control.visible && control.contains(control.mapFromItem(bar, spot))), "nothing stands there");
        mouseClick(opener, 10, 10);
        verify(opener.opens.open);
        mouseClick(bar, spot.x, spot.y);
        tryVerify(() => !opener.opens.open, 1000, "it closes");
    }

    // The list of a control that moved into "more" stands at "more"; the compositor may dismiss its popup before the press
    // reaches the bar or while it is held, as for the menu itself.
    function checkPressOnMoreClosesWhatItsMovedControlOpened(press: var, release: var): var {
        makeScene({ barWidth: 360 });
        const moved = named("in the background");
        verify(moved.overflowed, "it moved into more");
        const surface = moved.opens;
        const seen = [];
        surface.closedFor.connect(reason => seen.push(reason));
        for (const order of ["plain", "before the press", "while it is held"]) {
            moved.click();
            verify(surface.open, order);
            if (order === "before the press")
                surface.popupClosed(true);
            press(bar.more);
            if (order === "while it is held")
                surface.popupClosed(true);
            release(bar.more);
            tryVerify(() => !surface.open, 1000, `${order}: it closes`);
            verify(!bar.menu.open, `${order}: the press and its release open no menu`);
        }
        return seen;
    }

    function test_a_mouse_press_on_more_closes_the_list_a_moved_control_opened_and_opens_no_menu() {
        const seen = checkPressOnMoreClosesWhatItsMovedControlOpened(
            item => mousePress(item, 10, 10), item => mouseRelease(item, 10, 10));
        compare(seen.join(), "second-press,second-press,second-press");
    }

    function test_a_finger_press_on_more_closes_the_list_a_moved_control_opened_and_opens_no_menu() {
        const seen = checkPressOnMoreClosesWhatItsMovedControlOpened(
            item => touchEvent(item).press(0, item, 10, 10).commit(), item => touchEvent(item).release(0, item, 10, 10).commit());
        compare(seen.length, 3, "each close names one reason");
    }

    function test_a_press_on_more_with_nothing_open_still_opens_its_menu() {
        makeScene({ barWidth: 360 });
        mouseClick(bar.more, 10, 10);
        verify(bar.menu.open);
        verify(!named("in the background").opens.open);
    }

    function test_a_press_on_more_closes_what_a_control_left_in_the_bar_opened_and_opens_its_menu() {
        makeScene({});
        // The widest bar that needs "more": the typeface decides how wide that is, and only the last control has moved.
        for (let width = 1200; width > 0 && !bar.more.visible; width -= 10) {
            scene.barWidth = width;
            settle();
        }
        const background = named("in the background");
        verify(bar.more.visible, "more shows");
        compare(bar.plan.moved.map(control => control.objectName).join(), "controls");
        verify(!background.overflowed, "the background control stays in the bar");
        const seen = [];
        background.opens.closedFor.connect(reason => seen.push(reason));
        background.click();
        verify(background.opens.open);
        mouseClick(bar.more, 10, 10);
        tryVerify(() => !background.opens.open, 1000, "it closes");
        verify(bar.menu.open, "the menu of more opens");
        compare(seen.join(), "press-on-bar");
    }

    function test_the_middle_cuts_its_words_before_any_control_moves() {
        makeScene({ viewportHeight: 400 });
        const middle = named("middle");
        const others = controls();
        scene.barWidth = rowWidth(others) + 2 * bar.padding + bar.gap + 60;
        verify(!bar.more.visible);
        verify(others.every(control => control.visible));
        verify(middle.visible);
        compare(middle.width, 60);
        verify(middle.width < middle.implicitWidth);
        verify(findChild(middle, "part 0").width < findChild(middle, "part 0").implicitWidth || findChild(middle, "part 1").truncated);
    }

    function test_the_middle_is_gone_while_more_shows() {
        makeScene({ barWidth: 600 });
        verify(bar.more.visible);
        verify(!named("middle").visible);
    }

    function test_a_middle_given_its_implicit_width_cuts_no_part() {
        makeScene({ viewportHeight: 400 });
        const middle = named("middle");
        for (const parts of [["konsole"], ["Firefox"], ["Elisabeth Maria Hoffmann"], ["konsole", "~/projects: build the shell"], ["Kate", "notes.txt - 2:14 / 4:03"]]) {
            middle.parts = parts;
            middle.width = middle.implicitWidth;
            const last = findChild(middle, `part ${parts.length - 1}`);
            verify(!last.truncated, `${parts.join(" ")} is cut at its own width`);
            compare(last.width, last.implicitWidth);
        }
    }

    function test_the_last_part_of_the_middle_is_cut_and_the_others_keep_their_words() {
        makeScene({ viewportHeight: 400 });
        const middle = named("middle");
        const first = findChild(middle, "part 0");
        const second = findChild(middle, "part 1");
        scene.barWidth = rowWidth(controls()) + 2 * bar.padding + bar.gap + first.implicitWidth + Tokens.spaceS + 40;
        compare(first.width, first.implicitWidth);
        compare(second.x, Math.ceil(first.implicitWidth) + Tokens.spaceS);
        verify(second.truncated);
        compare(second.font.pixelSize, Tokens.fontSizeXs);
        compare(second.color, Tokens.color.textContrastHigh);
        compare(first.baselineOffset + first.y, second.baselineOffset + second.y, "one baseline");
    }

    function test_a_pinned_middle_keeps_its_words_up_to_half_the_bar_and_the_controls_make_room() {
        makeScene({ barWidth: 820, viewportHeight: 400 });
        const middle = named("middle");
        middle.parts = ["g", "then a place, a section, an item or a command, and the key for each of them in the palette, grouped, with the words of each group"];
        verify(!bar.more.visible, "unpinned, the middle gives way");
        middle.pinned = true;
        verify(middle.implicitWidth > 410);
        settle();
        compare(middle.width, 410);
        verify(bar.more.visible, "the controls make room");
        verify(middle.visible, "a pinned middle stays while more shows");
        const staying = controls().filter(control => control.visible);
        verify(rowWidth(staying.concat(middle, bar.more)) <= bar.width - 2 * bar.padding);
        const lastMoved = controls().filter(control => control.overflowed).reduce((most, control) => control.priority > most.priority ? control : most);
        verify(rowWidth(staying.concat(lastMoved, middle, bar.more)) > bar.width - 2 * bar.padding, "only as many move as half the bar needs");
        middle.parts = ["g", "then a place"];
        settle();
        compare(middle.width, middle.implicitWidth, "shorter words keep their own width");
        middle.pinned = false;
        settle();
        verify(controls().every(control => control.visible), "the controls come back");
    }

    function test_the_centre_item_stays_centred_and_nothing_runs_under_it() {
        for (const width of [1200, 900, 760]) {
            makeScene({ barWidth: width, withCentre: true });
            const centre = named("centre");
            compare(centre.x, Math.round((width - centre.width) / 2), `${width}px`);
            const shown = controls().concat(named("middle"), bar.more).filter(item => item.visible);
            for (const item of shown)
                verify(endOf(item) <= centre.x - bar.gap || item.x >= endOf(centre) + bar.gap, `${item.objectName} keeps clear of the centre at ${width}px`);
            const trailing = shown.filter(item => item.x > centre.x).sort((a, b) => a.x - b.x);
            compare(endOf(trailing[trailing.length - 1]), width - bar.padding, `the trailing side ends the bar at ${width}px`);
            for (let i = 1; i < trailing.length; i++)
                compare(trailing[i].x - endOf(trailing[i - 1]), bar.gap, `the trailing side stands together at ${width}px`);
        }
    }

    function test_the_trailing_side_keeps_a_gap_from_the_centre_item_up_to_the_last_pixel_of_its_room() {
        makeScene({ withCentre: true });
        const centre = named("centre");
        const trailing = controls().slice(1);
        // The trailing side runs from a gap after the centre to the padding; this width gives it exactly its controls.
        const exact = 2 * (rowWidth(trailing) + centre.width / 2 + bar.gap + bar.padding);
        scene.barWidth = exact;
        verify(!bar.more.visible);
        compare(trailing[0].x, endOf(centre) + bar.gap, "at exactly its room it stands a gap from the centre");
        scene.barWidth = exact - 2;
        verify(bar.more.visible, "a pixel less and a control moves into more");
        for (const item of trailing.concat(bar.more).filter(item => item.visible))
            verify(item.x >= endOf(centre) + bar.gap, `${item.objectName} keeps the gap`);
    }

    function test_a_pinned_middle_never_runs_under_the_centre_item() {
        makeScene({ barWidth: 1200, withCentre: true });
        const middle = named("middle");
        middle.pinned = true;
        middle.parts = ["konsole", "a title much longer than the room the leading side of the bar has to give it, longer still than that"];
        settle();
        verify(middle.width < middle.implicitWidth, "the leading side is full");
        compare(endOf(middle), named("centre").x - bar.gap);
        verify(named("back").overflowed, "the leading control makes room for it");
        verify(middle.visible, "and it stays while more shows");
    }

    function test_only_the_side_that_does_not_fit_gives_up_controls() {
        makeScene({ barWidth: 760, withCentre: true });
        named("back").priority = -1;
        verify(bar.more.visible);
        verify(named("back").visible, "the least important control stays where its side fits");
        verify(controls().slice(1).some(control => control.overflowed));
    }

    function test_a_control_the_leading_side_gives_away_is_in_more_at_the_end_of_the_trailing_side_that_fits() {
        makeScene({ barWidth: 1600, withCentre: true });
        named("back").text = "back to the place before this one, and to the one before that, and further back still, as far as the history of this window goes";
        settle();
        verify(named("back").overflowed, "the leading side gives it away");
        verify(controls().slice(1).every(control => !control.overflowed), "the trailing side keeps its own");
        verify(bar.more.visible, "more holds it");
        compare(endOf(bar.more), bar.width - bar.padding);
    }

    function test_with_a_centre_item_a_full_trailing_side_leaves_the_middle_ending_before_it() {
        makeScene({ barWidth: 760, withCentre: true });
        const middle = named("middle");
        verify(bar.more.visible);
        verify(!named("back").overflowed, "the leading side keeps its own");
        verify(middle.visible, "the middle stays");
        verify(middle.width > 0);
        compare(endOf(middle), named("centre").x - bar.gap);
    }

    function test_with_a_centre_item_the_unpinned_middle_takes_no_room_from_the_leading_side() {
        // As narrow as the bar will be, so its padding stays the same.
        makeScene({ barWidth: 300, withCentre: true });
        const back = named("back");
        const centre = named("centre");
        // The leading side runs from the padding to a gap before the centre; this width gives it exactly "back".
        const exact = 2 * (back.width + bar.padding + bar.gap + centre.width / 2);
        scene.barWidth = exact;
        verify(!back.overflowed, "at exactly its room the leading side keeps it");
        scene.barWidth = exact - 2;
        verify(back.overflowed, "a pixel less and it moves into more");
    }

    function test_with_a_centre_item_the_middle_is_gone_while_the_leading_side_has_given_a_control_away_unless_pinned() {
        makeScene({ barWidth: 1600, withCentre: true });
        const middle = named("middle");
        named("back").text = "back to the place before this one, and to the one before that, and further back still, as far as the history of this window goes";
        settle();
        verify(named("back").overflowed);
        verify(!middle.visible, "the unpinned middle has gone");
        middle.pinned = true;
        settle();
        verify(middle.visible, "a pinned one stays");
    }

    function test_a_control_coming_back_from_more_shows_only_once_the_others_have_made_room() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const pause = named("pause");
        pause.text = "pause every build of every branch, every pull request and every nightly run of the shell and its tests";
        settle();
        const moved = controls().filter(control => control.overflowed);
        verify(moved.length > 0 && moved.every(control => !control.showing), "they are in more");
        pause.text = "pause";
        holdGlide();
        for (const control of moved) {
            verify(control.wanted, `${control.objectName} is back in the bar`);
            verify(control.held && !control.showing, `${control.objectName} is not showing while the others glide`);
        }
        bar.reflow.run.complete();
        verify(moved.every(control => control.showing), "they show once the others have made room");
    }

    function test_among_equally_important_controls_the_last_moves_first() {
        makeScene({ viewportHeight: 400 });
        const first = named("in the background");
        const last = named("controls");
        first.text = last.text;
        settle();
        compare(first.width, last.width);
        const others = controls().filter(control => control !== first && control !== last);
        scene.barWidth = rowWidth(others.concat(first, bar.more)) + bar.gap + 2 * bar.padding;
        verify(last.overflowed);
        verify(!first.overflowed);
    }

    function test_the_bar_lays_out_again_when_a_word_changes() {
        makeScene({ viewportHeight: 400 });
        const pause = named("pause");
        verify(!bar.more.visible);
        pause.text = "pause every build of every branch, every pull request and every nightly run of the shell and its tests";
        settle();
        verify(bar.more.visible);
        pause.text = "pause";
        settle();
        verify(!bar.more.visible);
    }

    function test_a_press_on_the_middle_signals_tapped_and_a_press_beside_it_does_not() {
        makeScene({ viewportHeight: 400 });
        const middle = named("middle");
        const tapped = createTemporaryObject(spy, testCase, { target: middle, signalName: "tapped" });
        mouseClick(scene, middle.x + 4, scene.height - bar.height / 2);
        compare(tapped.count, 1);
        mouseClick(scene, named("back").x + 4, scene.height - bar.height / 2);
        compare(tapped.count, 1);
    }

    function test_the_figures_part_is_set_in_tabular_figures_and_the_next_part_follows_its_width() {
        makeScene({ viewportHeight: 400 });
        const middle = named("middle");
        middle.parts = ["Title", "2:14 / 4:03"];
        verify(!findChild(middle, "part 1").font.features.tnum, "no figures part, no tabular figures");
        middle.figuresPart = 1;
        compare(findChild(middle, "part 1").font.features.tnum, 1);
        verify(!findChild(middle, "part 0").font.features.tnum);
        compare(findChild(middle, "part 1").x, Math.ceil(findChild(middle, "part 0").implicitWidth) + Tokens.spaceS);
    }

    function test_a_new_kind_of_line_fades_in_over_the_short_duration_with_the_base_curve() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const middle = named("middle");
        const arrive = findChild(middle, "arrive");
        middle.kind = "music";
        verify(arrive.running);
        compare(arrive.duration, Tokens.durationShort);
        compare(arrive.easing.bezierCurve, Tokens.easeBase);
        arrive.pause();
        compare(findChild(middle, "part 0").opacity, 0);
        arrive.complete();
        compare(findChild(middle, "part 0").opacity, 1);
    }

    function test_a_new_title_of_the_same_kind_changes_at_once() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const middle = named("middle");
        middle.kind = "window";
        findChild(middle, "arrive").complete();
        middle.parts = ["konsole", "another title"];
        verify(!findChild(middle, "arrive").running);
        compare(findChild(middle, "part 1").opacity, 1);
    }

    function test_at_800px_a_line_of_music_gives_way_before_any_control() {
        makeScene({ barWidth: 800, viewportHeight: 400 });
        const middle = named("middle");
        middle.figuresPart = 1;
        middle.parts = ["A long title of a song · An artist with a long name", "12:14 / 24:03"];
        verify(!bar.more.visible);
        verify(controls().every(control => control.visible));
        verify(middle.width < middle.implicitWidth);
        compare(findChild(middle, "part 0").width, findChild(middle, "part 0").implicitWidth, "the first part keeps its words");
    }

    function test_when_a_control_widens_the_others_glide_to_their_new_places_over_duration_moderate_and_ease_base() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const messages = named("messages");
        messages.count = 9;
        settle();
        const items = laidOut();
        const from = places(items);
        messages.count = 10;
        compare(bar.reflow.run.duration, Tokens.durationModerate);
        compare(bar.reflow.run.easing.type, Easing.Bezier);
        compare(bar.reflow.run.easing.bezierCurve, Tokens.easeBase);
        holdGlide();
        bar.reflow.progress = easeBase.valueForProgress(0.5);
        const half = places(items);
        compare(findChild(messages, "box").width, messages.width, "its box widens with it, its words stand as they are");
        bar.reflow.run.complete();
        const to = places(items);
        verify(to[3].x < from[3].x, "the controls before it make room");
        compare(to[6].x, from[6].x, "the ones after it stay");
        for (let i = 0; i < items.length; i++) {
            verify(Math.abs(half[i].x - halfway(from[i].x, to[i].x)) <= 1, `${items[i].objectName} halfway: ${half[i].x}`);
            verify(Math.abs(half[i].width - halfway(from[i].width, to[i].width)) <= 1, `${items[i].objectName} halfway: ${half[i].width} wide`);
        }
        verify(half[5].width > from[5].width && half[5].width < to[5].width, "it widens along");
    }

    function test_while_a_control_widens_nothing_overlaps() {
        for (const withCentre of [false, true]) {
            Prefs.motion = "on";
            makeScene({ viewportHeight: 400, withCentre, barWidth: withCentre ? 1400 : 1200 });
            settle();
            checkClearAllAlong(`centre ${withCentre}`, () => (named("messages").count = 10));
        }
    }

    // The toast has run out while "messages" is away: its count widens, the others glide, and the face comes back as they do.
    function test_while_a_count_widens_away_the_others_glide_as_the_face_comes_back_and_nothing_overlaps() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400, withCentre: true, barWidth: 1400 });
        const messages = named("messages");
        messages.count = 9;
        settle();
        messages.away = true;
        findChild(messages, "giveWayRun").complete();
        const narrow = messages.width;
        messages.count = 10;
        holdGlide();
        messages.away = false;
        verify(findChild(messages, "giveWayRun").running, "the face comes back while the others glide");
        compare(findChild(messages, "count").text, " 10", "in the new width");
        verify(messages.implicitWidth > narrow);
        for (let step = 0; step <= 10; step++) {
            bar.reflow.progress = step / 10;
            checkClear(`at ${step / 10}`);
        }
        bar.reflow.run.complete();
        compare(messages.width, messages.implicitWidth);
    }

    function test_a_control_that_goes_fades_out_where_it_stands_and_then_the_others_close_the_gap() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const background = named("in the background");
        const pause = named("pause");
        const at = background.x;
        const from = pause.x;
        const started = Date.now();
        scene.backgroundShown = false;
        verify(background.visible, "it stays while it fades");
        verify(bar.settling);
        verify(!bar.gliding, "the others wait");
        holdGlide();
        verify(Date.now() - started >= Tokens.durationQuick - 2, "after duration-quick");
        verify(!background.visible, "it has gone before the others move");
        compare(background.x, at, "it faded where it stood");
        bar.reflow.progress = 0;
        compare(pause.x, from, "they start where they stood");
        bar.reflow.run.complete();
        verify(pause.x > from, "and close the gap");
        compare(endOf(pause), named("messages").x - bar.gap);
    }

    function test_a_control_that_goes_fades_out_over_duration_quick_with_ease_out() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const background = named("in the background");
        const stray = Glide.strayOnWay(testCase, background, "opacity", () => (scene.backgroundShown = false), 0, Tokens.durationQuick, easeOut);
        verify(stray < 0.03, `strays ${stray}`);
        verify(!background.visible, "it has gone once it has faded");
        verify(!bar.settling);
    }

    function test_a_control_that_comes_fades_in_over_duration_short_on_ease_landing() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400, backgroundShown: false });
        const background = named("in the background");
        scene.backgroundShown = true;
        holdGlide();
        findChild(background, "fade").entry = 0;
        const stray = Glide.strayOnWay(testCase, background, "opacity", () => bar.reflow.run.complete(), 1, Tokens.durationShort, landing);
        verify(stray < 0.03, `strays ${stray}`);
    }

    function test_a_control_that_goes_as_it_still_fades_in_turns_round_at_the_opacity_it_has() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400, backgroundShown: false });
        const background = named("in the background");
        const fade = findChild(background, "fade");
        scene.backgroundShown = true;
        holdGlide();
        bar.reflow.run.complete();
        fade.halt();
        fade.entry = 0.8;
        const stray = Glide.strayOnWay(testCase, background, "opacity", () => (scene.backgroundShown = false), 0, 0.8 * Tokens.durationQuick, easeOut);
        verify(stray < 0.03, `strays ${stray}`);
    }

    function test_a_change_of_the_room_the_bar_has_ends_its_fades_and_lays_it_out_at_once() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const background = named("in the background");
        scene.backgroundShown = false;
        verify(bar.settling, "it fades out");
        scene.barWidth = 1100;
        verify(!bar.settling && !bar.gliding, "nothing waits or glides");
        verify(!background.visible, "it has gone at once");
        const shown = laidOut().filter(item => item.visible);
        compare(endOf(shown[shown.length - 1]), bar.width - bar.padding, "the bar ends at its new end");
        checkClear("in the new room");
        scene.backgroundShown = true;
        holdGlide();
        verify(!background.visible, "it waits unseen while the others make room");
        bar.reflow.run.complete();
        verify(background.visible, "it shows once they have");
        verify(background.opacity < 1, "it fades in");
        scene.barWidth = 1200;
        compare(background.opacity, 1, "it is there at once");
        checkClear("back in the old room");
    }

    function test_after_a_change_of_its_room_a_control_that_goes_fades_out_again() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const background = named("in the background");
        scene.barWidth = 1100;
        settle();
        scene.backgroundShown = false;
        verify(background.visible && background.fading, "it fades out where it stands");
        verify(bar.settling, "the others wait for it");
    }

    function test_after_a_change_of_its_room_a_control_that_widens_moves_the_others_with_a_glide_again() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        scene.barWidth = 1100;
        settle();
        named("messages").count = 10;
        verify(bar.gliding);
    }

    function test_after_a_change_of_its_room_a_control_that_comes_fades_in_again() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400, backgroundShown: false });
        const background = named("in the background");
        scene.barWidth = 1100;
        settle();
        scene.backgroundShown = true;
        tryVerify(() => background.visible, 1000, "it comes once the others have made room");
        verify(background.opacity < 1, "with a fade");
    }

    function test_while_a_control_goes_nothing_overlaps() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        checkClearAllAlong("going", () => (scene.backgroundShown = false));
    }

    function test_a_control_that_comes_waits_unseen_where_it_rests_until_the_others_have_glided_aside_then_fades_in() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400, backgroundShown: false });
        const background = named("in the background");
        const pause = named("pause");
        const from = pause.x;
        scene.backgroundShown = true;
        verify(!background.visible, "unseen as the glide begins");
        holdGlide();
        bar.reflow.progress = 0;
        const at = background.x;
        compare(pause.x, from, "the others start where they stood");
        for (const share of [0.25, 0.5, 0.75, 1]) {
            bar.reflow.progress = easeBase.valueForProgress(share);
            verify(!background.visible, `still unseen at ${share} of the glide`);
        }
        bar.reflow.run.complete();
        verify(background.visible, "it comes once the glide has ended");
        compare(background.opacity, 0, "from nothing");
        verify(findChild(background, "fade").arriving, "fading in");
        compare(background.x, at, "where it waited");
        verify(pause.x < from, "the others made room");
        compare(endOf(pause), background.x - bar.gap);
        tryCompare(background, "opacity", 1);
    }

    // A newer change while the others glide, here a count that widens, glides on from where they show; what came waits
    // for that glide too.
    function test_a_control_that_comes_waits_through_a_newer_glide_that_begins_before_the_first_ends() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400, backgroundShown: false });
        const background = named("in the background");
        scene.backgroundShown = true;
        holdGlide();
        bar.reflow.progress = 0.5;
        named("messages").count = 10;
        holdGlide();
        verify(!background.visible, "it still waits");
        bar.reflow.run.complete();
        verify(background.visible, "and comes once that glide has ended");
    }

    function test_a_control_that_comes_leaves_and_comes_again_waits_for_the_glide_each_time() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400, backgroundShown: false });
        const background = named("in the background");
        for (const round of [1, 2]) {
            scene.backgroundShown = true;
            holdGlide();
            verify(!background.visible, `round ${round}: it waits unseen`);
            bar.reflow.run.complete();
            verify(background.visible && background.opacity < 1, `round ${round}: then fades in`);
            tryCompare(background, "opacity", 1);
            scene.backgroundShown = false;
            verify(background.fading, `round ${round}: it fades out`);
            settle();
            verify(!background.visible);
        }
    }

    function test_while_a_control_comes_nothing_overlaps_and_it_shows_only_once_the_others_have_made_room() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400, backgroundShown: false });
        checkClearAllAlong("coming", () => (scene.backgroundShown = true));
    }

    function test_controls_moving_into_more_fade_out_first_then_more_comes_and_the_rest_glide() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const pause = named("pause");
        pause.text = "pause every build of every branch, every pull request and every nightly run of the shell and its tests";
        const moving = controls().filter(control => control.overflowed);
        verify(moving.length > 0);
        verify(moving.every(control => control.visible), "they fade out where they stand");
        verify(!bar.more.visible, "more waits for them");
        holdGlide();
        verify(moving.every(control => !control.visible));
        verify(!bar.more.visible, "more waits while the rest glide");
        bar.reflow.run.complete();
        verify(bar.more.visible && bar.more.opacity < 1, "then fades in");
        checkClear("full");
    }

    function test_under_reduced_motion_the_bar_lays_itself_out_at_once() {
        Prefs.motion = "off";
        makeScene({ viewportHeight: 400 });
        const messages = named("messages");
        messages.count = 10;
        verify(!bar.gliding);
        compare(endOf(messages), named("theme").x - bar.gap, "it widened at once");
        scene.backgroundShown = false;
        verify(!named("in the background").visible, "gone at once");
        verify(!bar.settling && !bar.gliding);
        compare(endOf(named("pause")), messages.x - bar.gap, "the gap closed at once");
        scene.backgroundShown = true;
        verify(named("in the background").visible, "back at once");
        compare(named("in the background").opacity, 1);
        verify(!bar.gliding);
        named("pause").text = "pause every build of every branch, every pull request and every nightly run of the shell and its tests";
        verify(bar.more.visible, "more at once");
        compare(bar.more.opacity, 1);
        verify(controls().filter(control => control.overflowed).every(control => !control.visible));
        checkClear("reduced");
    }

    function test_contact_sheet() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ContactSheets.colourSets) {
            useColours(theme);
            const sheet = createTemporaryObject(sheetComponent, testCase);
            const more = findChild(sheet, "narrow").more;
            mouseClick(more, 10, 10);
            // Away from "more", so its tint is the open menu's and not the pointer's.
            mouseMove(testCase, 1, 1);
            tryVerify(() => findChild(more, "press").opacity === 1, 1000, "more holds its tint");
            const back = findChild(findChild(sheet, "wide"), "back");
            Tips.show(findChild(back, "box"), back.disabledReason);
            waitForRendering(sheet);
            wait(Tokens.durationShort + 50);
            grabImage(sheet).save(`appbar-sheet-${theme}.png`);
        }
    }

    // A wide bar with the centre item and a disabled control showing its reason, a bar full at 760px with more open, a
    // pinned middle with the side panel open on "messages", the middle with music and the side panel open on "controls".
    Component {
        id: sheetComponent

        Rectangle {
            width: 1200
            height: 600
            color: Tokens.color.bg

            // Under the glass: a status fill, so the bar's translucency shows.
            component Ground: Rectangle {
                x: 0
                width: 300
                height: 72
                color: Tokens.color.statusInfoTile
            }

            component Bar: AppBar {
                id: barInSheet

                property alias middle: line
                // The opener whose facet of the side panel is open, as the shell's bar sets it.
                property string panelFacet: ""

                width: 1200
                viewportHeight: 600
                area: Qt.size(width, 600)
                centre: slot

                AppBarButton { objectName: "back"; icon: "window"; text: "back"; priority: 3; disabledReason: "comes with the palette" }
                AppBarMiddle { id: line; parts: ["konsole", "~/projects: build the shell"] }
                Text { id: slot; text: "14:32"; font.pixelSize: Tokens.fontSizeXs; font.weight: Tokens.fontWeightSemibold; color: Tokens.color.textPrimary }
                AppBarButton { icon: "window"; text: "in the background"; priority: 0 }
                AppBarButton { icon: "bell"; text: "messages"; priority: 2; expandable: true; expanded: barInSheet.panelFacet === "messages" }
                AppBarButton { icon: "tune"; text: "controls"; priority: 1; expandable: true; expanded: barInSheet.panelFacet === "controls" }
            }

            Ground { y: 24 }
            Ground { y: 344 }
            Ground { y: 464 }
            Bar { id: wide; objectName: "wide"; y: 40 }
            Bar { objectName: "narrow"; y: 360; width: 760 }
            Bar { y: 480; width: 1000; panelFacet: "messages"; Component.onCompleted: middle.pinned = true }
            Ground { y: 184 }
            Bar {
                y: 200
                panelFacet: "controls"
                Component.onCompleted: {
                    middle.figuresPart = 1;
                    middle.parts = ["Titel · Interpret", "2:14 / 4:03"];
                }
            }

            Tooltip {
                readonly property var place: target ? wide.tipPlace(target, Qt.size(width, height)) : { x: 0, y: 0, side: "above" }

                x: wide.x + place.x
                y: wide.y + place.y
                side: place.side
            }
        }
    }

    function test_a_control_that_goes_stays_visible_until_it_has_faded_out() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const background = named("in the background");
        const changes = [];
        background.visibleChanged.connect(() => changes.push(background.opacity));
        scene.backgroundShown = false;
        compare(changes, []);
        tryVerify(() => !background.visible, 2000);
        compare(changes, [0], "it hides once, faded out");
    }

    function test_a_control_that_comes_back_as_it_still_fades_out_turns_round_at_the_opacity_it_has() {
        Prefs.motion = "on";
        makeScene({ viewportHeight: 400 });
        const background = named("in the background");
        const fade = findChild(background, "fade");
        scene.backgroundShown = false;
        verify(fade.leaving, "premise");
        fade.pause();
        fade.entry = 0.4;
        const stray = Glide.strayOnWay(testCase, background, "opacity", () => (scene.backgroundShown = true), 1, 0.6 * Tokens.durationShort, landing);
        verify(stray < 0.03, `strays ${stray}`);
    }
}
