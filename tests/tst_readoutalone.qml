pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets
import "ReadoutLine.js" as ReadoutLine
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "ReadoutAlone"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 700
    height: 300

    Component {
        id: aloneComponent

        ReadoutAlone {
            width: implicitWidth
            height: implicitHeight
            info: testCase.infoOf("lautstärke", "speaker", 0.81, "81%")
        }
    }

    // An info about what its word names.
    function infoOf(word: string, icon: string, level: real, text: string): var {
        return { subject: word, word, icon, level, text, spoken: `${word} ${text}` };
    }

    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var alone
    property var hold
    property var passage
    readonly property easingCurve landing: ({ type: Easing.Bezier, bezierCurve: Tokens.easeLanding })
    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
    property real restingY

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        alone = createTemporaryObject(aloneComponent, testCase);
        hold = findChild(alone, "hold");
        passage = findChild(alone, "passage");
        restingY = 0;
    }

    function cleanup() {
        Prefs.theme = "system";
        Prefs.motion = "system";
    }

    // The display on screen at rest.
    function showAlone() {
        alone.away = true;
        alone.press();
        tryCompare(alone, "settled", true, 2000);
    }

    // The hold runs out.
    function expire() {
        hold.stop();
        hold.triggered();
    }

    // Shows a moment of the way in or out: stops the animation and sets where it stands, 0 to 1.
    function stopAt(entry: real) {
        passage.pause();
        alone.entry = entry;
    }

    function test_a_key_without_a_full_screen_window_shows_nothing() {
        alone.press();
        verify(!alone.mapped);
        verify(!alone.glass.visible);
        verify(!hold.running);
    }

    function test_under_a_full_screen_window_the_glass_shows_the_bar_s_line_with_the_bar_s_padding_as_wide_as_it() {
        alone.away = true;
        alone.press();
        verify(alone.mapped);
        tryCompare(alone, "settled", true, 2000);
        const face = findChild(alone, "icon").parent;
        ReadoutLine.verify(testCase, face, Tokens, Geometry, zeroIn(findChild(alone, "value")));
        compare(face.mapToItem(alone.glass, 0, 0).x, Tokens.spaceM);
        compare(face.y, 0);
        compare(face.width, face.implicitWidth);
        compare(face.height, Tokens.appbarHeight, "the line is centred on the bar's height");
        compare(alone.implicitWidth, face.implicitWidth + 2 * Tokens.spaceM);
        compare(alone.glass.width, alone.width);
        compare(findChild(face, "icon").name, "speaker");
    }

    function test_without_a_level_the_glass_shows_the_icon_and_the_value_alone() {
        alone.away = true;
        alone.info = infoOf("tastatur", "edit", -1, "English (US)");
        alone.press();
        const face = findChild(alone, "icon").parent;
        ReadoutLine.verify(testCase, face, Tokens, Geometry, zeroIn(findChild(alone, "value")));
        compare(alone.glass.width, face.implicitWidth + 2 * Tokens.spaceM);
    }

    function test_the_word_is_said_but_not_shown() {
        alone.away = true;
        alone.press();
        compare(alone.Accessible.name, "lautstärke 81%");
        compare(ReadoutLine.shownTexts(alone), ["81%"]);
    }

    function test_the_glass_is_the_bar_s_height_and_glass() {
        compare(alone.glass.height, Tokens.appbarHeight);
        compare(alone.glass.color, Tokens.color.glass);
        compare(findChild(alone, "hairline"), null, "glass has no line");
        compare(alone.height, Tokens.appbarHeight);
        compare(Geometry.toastRise, 12);
    }

    function zeroIn(value: var): real {
        zeroMetrics.font = value.font;
        return zeroMetrics.advanceWidth;
    }

    TextMetrics {
        id: zeroMetrics

        text: "0"
    }

    function test_it_stays_the_hold_and_then_goes_and_is_unmapped_after_the_way_out() {
        showAlone();
        compare(hold.interval, Tokens.durationLevel);
        verify(hold.running);
        expire();
        verify(alone.mapped);
        verify(alone.leaving);
        tryCompare(alone, "mapped", false, 2000);
        compare(alone.entry, 0);
        verify(!alone.glass.visible);
    }

    function test_a_further_key_keeps_the_display_without_a_new_arrival() {
        showAlone();
        alone.press();
        verify(!passage.running);
        verify(hold.running);
        compare(alone.entry, 1);
        verify(alone.settled);
    }

    function test_a_key_on_the_way_out_turns_it_round_where_it_stands_and_starts_the_hold() {
        showAlone();
        expire();
        stopAt(0.4);
        const stray = Glide.strayOnWay(testCase, alone, "entry", () => alone.press(), 1, 0.6 * Tokens.durationModerate, landing);
        verify(stray < 0.03, `strays ${stray}`);
        verify(alone.settled && !alone.leaving);
        verify(hold.running);
    }

    function test_the_display_is_gone_at_once_when_the_full_screen_window_ends() {
        showAlone();
        alone.away = false;
        verify(!alone.mapped);
        compare(alone.entry, 0);
        verify(!hold.running);
        verify(!passage.running);
    }

    function test_the_way_in_rises_twelve_pixels_with_a_fade_over_duration_moderate_on_ease_landing() {
        alone.away = true;
        alone.press();
        compare(alone.entry, 0);
        for (const entry of [0, 0.4, 1]) {
            stopAt(entry);
            fuzzyCompare(alone.glass.opacity, entry, 1e-9);
            fuzzyCompare(alone.glass.y, restingY + (1 - entry) * Geometry.toastRise, 1e-9);
        }
        passage.halt();
        alone.entry = 0;
        const stray = Glide.strayOnWay(testCase, alone, "entry", () => passage.arrive(), 1, Tokens.durationModerate, landing);
        verify(stray < 0.03, `strays ${stray}`);
    }

    function test_the_way_out_sinks_with_a_fade_over_duration_quick_on_ease_out() {
        showAlone();
        const stray = Glide.strayOnWay(testCase, alone, "entry", expire, 0, Tokens.durationQuick, easeOut);
        verify(stray < 0.03, `strays ${stray}`);
        verify(!alone.mapped);
    }

    function test_the_surface_stays_mapped_from_the_first_key_through_the_way_out_and_a_key_during_it() {
        mappedSpy.target = alone;
        mappedSpy.clear();
        showAlone();
        compare(mappedSpy.count, 1);
        expire();
        stopAt(0.5);
        alone.press();
        tryCompare(alone, "settled", true, 2000);
        compare(mappedSpy.count, 1);
        expire();
        tryCompare(alone, "mapped", false, 2000);
        compare(mappedSpy.count, 2);
    }

    function test_a_newly_mapped_surface_starts_its_way_in_with_its_first_frame() {
        alone.away = true;
        alone.press();
        verify(alone.awaitsFrame);
        verify(passage.paused);
        compare(alone.entry, 0);
        tryCompare(alone, "awaitsFrame", false, 2000);
        verify(!passage.paused);
        tryCompare(alone, "settled", true, 2000);
    }

    function test_a_further_key_restarts_the_hold() {
        hold.interval = 800;
        alone.away = true;
        alone.press();
        wait(500);
        const shown = Glide.record(alone, "shown");
        const further = Date.now();
        alone.press();
        tryCompare(alone, "shown", false, 3000);
        verify(shown[0].at - further >= 500, "the further key starts the hold again");
        tryCompare(alone, "mapped", false, 3000);
    }

    SignalSpy {
        id: mappedSpy

        signalName: "mappedChanged"
    }

    SignalSpy {
        id: saidSpy

        signalName: "announced"
    }

    function saidWords(): var {
        return saidSpy.signalArguments.map(args => args[0]);
    }

    function test_under_a_full_screen_window_a_key_itself_says_nothing_and_news_after_it_is_announced_politely() {
        saidSpy.target = alone;
        saidSpy.clear();
        alone.away = true;
        alone.press();
        compare(saidSpy.count, 0);
        alone.say("lautstärke 86%");
        alone.say("mikrofon stumm");
        compare(saidWords(), ["lautstärke 86%", "mikrofon stumm"]);
        compare(saidSpy.signalArguments[0][1], Accessible.Polite);
    }

    function test_nothing_is_announced_without_a_full_screen_window_or_after_the_display_has_gone() {
        saidSpy.target = alone;
        saidSpy.clear();
        alone.press();
        alone.say("lautstärke 50%");
        compare(saidSpy.count, 0);
        showAlone();
        expire();
        alone.say("lautstärke 40%");
        compare(saidSpy.count, 0);
    }

    function test_news_after_a_key_on_the_way_out_is_announced() {
        saidSpy.target = alone;
        showAlone();
        saidSpy.clear();
        expire();
        alone.press();
        alone.say("lautstärke 86%");
        compare(saidWords(), ["lautstärke 86%"]);
    }

    function test_under_reduced_motion_the_display_comes_and_goes_at_once_but_stays_its_time() {
        Prefs.motion = "off";
        failOnWarning(/setPaused|TypeError|ReferenceError|Binding loop/);
        compare(hold.interval, Tokens.durationLevel);
        alone.away = true;
        alone.press();
        tryCompare(alone, "settled", true, 500);
        compare(alone.glass.y, restingY);
        expire();
        tryCompare(alone, "mapped", false, 500);
    }

    function test_a_second_other_info_leafs_in_and_the_same_one_changes_in_place() {
        showAlone();
        const content = findChild(alone, "content");
        alone.info = infoOf("lautstärke", "speaker", 0.86, "86%");
        compare(findChild(content, "parting"), null, "the same thing changes in place");
        alone.info = infoOf("anordnung", "arrangement-left", -1, "eins groß links");
        compare(findChild(content, "parting").valueText, "86%", "the one before leaves");
        compare(findChild(content, "current").valueText, "eins groß links");
        compare(alone.implicitWidth, findChild(content, "current").implicitWidth + 2 * Tokens.spaceM);
        tryVerify(() => findChild(content, "parting") === null, 1000);
    }

    function test_a_display_that_loses_its_info_to_another_screen_goes_before_its_hold_has_passed() {
        showAlone();
        alone.leave();
        verify(!alone.shown && alone.leaving);
        verify(!hold.running);
        tryCompare(alone, "mapped", false, 2000);
        alone.leave();
        verify(!alone.mapped);
    }

    function test_contact_sheet() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        const shown = [
            infoOf("lautstärke", "speaker", 0.6, "60%"),
            infoOf("mikrofon", "microphone-muted", 0, "stumm"),
            infoOf("helligkeit", "theme", 0.35, "35%"),
            infoOf("anordnung", "arrangement-left", -1, "eins groß links")
        ];
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            Prefs.motion = "off";
            const sheet = createTemporaryObject(sheetComponent, testCase, { shown });
            for (const one of sheet.children.filter(child => child.objectName === "one")) {
                findChild(one, "hold").interval = 60000;
                one.away = true;
                one.press();
            }
            waitForRendering(sheet);
            grabImage(sheet).save(`readout-alone-sheet-${theme}.png`);
        }
    }

    // The display with each of the four values on the ground, as it stands over a full-screen window.
    Component {
        id: sheetComponent

        Rectangle {
            id: sheet

            required property var shown

            width: 2 * Tokens.tileUnit + 160
            height: 4 * (Tokens.appbarHeight + 20) + 20
            color: Tokens.color.bg

            Repeater {
                model: sheet.shown

                delegate: ReadoutAlone {
                    id: one

                    required property var modelData
                    required property int index

                    objectName: "one"
                    x: 20
                    y: 20 + index * (Tokens.appbarHeight + 20)
                    width: implicitWidth
                    height: implicitHeight
                    info: modelData
                }
            }
        }
    }
}
