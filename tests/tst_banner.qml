pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "Banner"
    visible: true
    when: windowShown
    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })
    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
    readonly property easingCurve landing: ({ type: Easing.Bezier, bezierCurve: Tokens.easeLanding })
    width: 1000
    height: 600

    property Item scene
    property Banner banner
    property Toaster toaster
    property var remedied: []

    Component {
        id: sceneComponent

        Item {
            width: 1000
            height: 600

            Column {
                width: parent.width

                Banner {
                    objectName: "banner"
                    width: parent.width
                    toaster: toasts
                    order: ["halted", "offline", "paused", "readonly"]
                    bannerStates: ({
                            halted: { word: "halted", status: "error", alert: true, text: "Every run has stopped.", action: "retry now", on: "The system halted", off: "The system runs again. Runs pick up where they stopped." },
                            offline: { word: "offline", text: "Changes are kept on this device.", action: "try again", on: "You are offline", off: "Back online. Changes are sent." },
                            paused: { word: "paused", status: "warning", text: "Runs wait until you resume them.", action: "resume", on: "Runs paused", off: "Runs resumed. The queue moves again." },
                            readonly: { word: "read-only", since: "until", until: "15:00", text: "Maintenance.", on: "Maintenance started", off: "Maintenance finished. Changes are open again." }
                        })
                }

                Item {
                    objectName: "place"
                    width: parent.width
                    height: 200
                }
            }

            Toaster {
                id: toasts

                objectName: "toaster"
                width: parent.width
            }
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "off";
        remedied = [];
        scene = createTemporaryObject(sceneComponent, testCase);
        banner = findChild(scene, "banner");
        toaster = findChild(scene, "toaster");
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.theme = "system";
    }

    function test_an_alert_is_never_hidden_even_when_its_state_is_marked_hideable() {
        banner.bannerStates = Object.assign({}, banner.bannerStates, { halted: Object.assign({ hideable: true }, banner.bannerStates.halted) });
        banner.set("halted", true, {});
        verify(!findChild(banner, "hide").visible, "no × on an alert");
        banner.hide();
        compare(banner.shown, "halted");
        verify(!banner.isHidden("halted"));
    }

    function test_the_most_severe_state_that_is_on_holds_the_banner() {
        verify(!banner.visible);
        compare(banner.height, 0, "no state, no height");
        banner.set("paused", true, {});
        compare(banner.shown, "paused");
        banner.set("halted", true, {});
        compare(banner.shown, "halted");
        banner.set("offline", true, {});
        compare(banner.shown, "halted", "one banner at a time");
        banner.set("halted", false, {});
        compare(banner.shown, "offline");
        verify(banner.isOn("paused"));
    }

    function test_a_state_stands_on_its_status_fill_and_the_neutral_one_on_surface_with_no_line() {
        Prefs.theme = "dark";
        banner.set("paused", true, {});
        compare(findChild(banner, "fill").color, Tokens.color.statusWarningTile);
        compare(findChild(banner, "word").color, Tokens.color.textPrimary);
        compare(findChild(banner, "time").color, Tokens.color.textPrimary, "secondary text takes the primary colour on a fill");
        banner.set("paused", false, {});
        banner.set("offline", true, {});
        compare(findChild(banner, "fill").color, Tokens.color.surface);
        compare(findChild(banner, "fill").children.length, 0, "surface alone parts the neutral state from the ground, no line");
    }

    function test_a_state_comes_in_once_with_a_fade_and_8px_and_a_new_sentence_is_written_in_place() {
        Prefs.motion = "on";
        banner.set("paused", true, {});
        const passage = findChild(banner, "passage");
        verify(passage.arriving);
        compare(banner.entry, 0);
        compare(banner.opacity, 0);
        compare(banner.transform[0].y, -Geometry.bannerShift);
        tryCompare(passage, "arriving", false, 2000);
        compare(banner.entry, 1);
        compare(banner.transform[0].y, 0);
        banner.update("paused", "Runs wait until you resume them: 3 so far.");
        compare(findChild(banner, "sentence").text, "Runs wait until you resume them: 3 so far.");
        verify(!passage.arriving, "it does not move again");
        banner.set("paused", true, { text: "Runs wait until you resume them: 4 so far." });
        compare(findChild(banner, "sentence").text, "Runs wait until you resume them: 4 so far.");
        verify(!passage.arriving);
    }

    // The room it takes glides on its own curve, longer than the banner fades out.
    function test_it_arrives_over_duration_moderate_on_ease_landing_and_leaves_over_duration_quick_on_ease_out() {
        Prefs.motion = "on";
        const arriving = Glide.strayOnWay(testCase, banner, "entry", () => banner.set("offline", true, {}), 1, Tokens.durationModerate, landing);
        verify(arriving < 0.03, `arriving strays ${arriving}`);
        tryVerify(() => banner.height === banner.contentHeight, 2000);
        const leaving = Glide.strayOnWay(testCase, banner, "entry", () => banner.set("offline", false, {}), 0, Tokens.durationQuick, easeOut);
        verify(leaving < 0.03, `leaving strays ${leaving}`);
    }

    // Its room glides on a curve of its own, longer than the banner fades out.
    function test_its_room_opens_and_closes_as_a_glide_over_duration_moderate_on_ease_base() {
        Prefs.motion = "on";
        banner.set("offline", true, {});
        const whole = banner.contentHeight;
        tryVerify(() => banner.height === whole, 2000);
        const closing = Glide.strayOnWay(testCase, banner, "height", () => banner.set("offline", false, {}), 0, Tokens.durationModerate, easeBase);
        verify(closing < 0.03, `closing strays ${closing}`);
        tryVerify(() => !banner.leaving && !banner.visible, 2000);
        const opening = Glide.strayOnWay(testCase, banner, "height", () => banner.set("offline", true, {}), whole, Tokens.durationModerate, easeBase);
        verify(opening < 0.03, `opening strays ${opening}`);
    }

    function test_it_stays_visible_from_the_end_of_its_state_or_a_press_on_hide_until_its_room_has_closed() {
        Prefs.motion = "on";
        banner.bannerStates = Object.assign({}, banner.bannerStates, { offline: Object.assign({ hideable: true }, banner.bannerStates.offline) });
        const changes = [];
        banner.visibleChanged.connect(() => changes.push([banner.visible, banner.height]));
        for (const goes of [() => banner.hide(), () => banner.set("offline", false, {})]) {
            banner.set("offline", false, {});
            banner.set("offline", true, {});
            tryVerify(() => banner.entry === 1 && banner.height === banner.contentHeight, 2000);
            changes.length = 0;
            goes();
            verify(banner.leaving);
            compare(changes, []);
            tryVerify(() => !banner.leaving, 2000);
            compare(changes, [[false, 0]], "it hides once, its room closed");
        }
    }

    function test_a_state_that_comes_back_as_the_banner_leaves_turns_it_round_and_its_room_opens_from_the_height_it_has() {
        Prefs.motion = "on";
        banner.set("offline", true, {});
        tryVerify(() => banner.entry === 1 && banner.height === banner.contentHeight, 2000);
        banner.set("offline", false, {});
        const passage = findChild(banner, "passage");
        const room = findChild(banner, "roomGlide");
        passage.pause();
        room.pause();
        banner.entry = 0.4;
        banner.room = 0.5;
        const had = banner.height;
        verify(had > 0 && had < banner.contentHeight, "premise: half closed");
        const stray = Glide.strayOnWay(testCase, banner, "entry", () => {
            banner.set("offline", true, {});
            compare(banner.height, had, "the room opens from the height it has");
        }, 1, 0.6 * Tokens.durationModerate, landing);
        verify(stray < 0.03, `strays ${stray}`);
        tryVerify(() => banner.height === banner.contentHeight, 2000);
        verify(!banner.leaving && banner.visible);
    }

    // What the item shows of itself: its own opacity times every ancestor's.
    function shownOpacity(item) {
        let opacity = 1;
        for (let p = item; p; p = p.parent)
            opacity *= p.opacity;
        return opacity;
    }

    // Stops the way in half through its time, whatever the machine's pace.
    function holdHalfWayIn() {
        const passage = findChild(banner, "passage");
        const room = findChild(banner, "roomGlide");
        verify(passage.arriving && room.running, "it comes in");
        passage.halt();
        room.pause();
        banner.entry = 0.5;
        banner.room = 0.5;
    }

    function test_the_whole_banner_fades_in_and_moves_8px_its_fill_too() {
        Prefs.motion = "on";
        banner.set("offline", true, {});
        holdHalfWayIn();
        const entry = banner.entry;
        verify(entry > 0 && entry < 1, `on its way: ${entry}`);
        const fill = findChild(banner, "fill");
        fuzzyCompare(shownOpacity(fill), entry, 1e-9);
        fuzzyCompare(fill.mapToItem(scene, 0, 0).y, -(1 - entry) * Geometry.bannerShift, 1e-6, "the fill moves with the words");
        fuzzyCompare(shownOpacity(findChild(banner, "word")), entry, 1e-9);
    }

    function test_its_height_grows_as_it_comes_so_the_place_below_moves_with_it() {
        Prefs.motion = "on";
        banner.set("offline", true, {});
        const place = findChild(scene, "place");
        holdHalfWayIn();
        verify(banner.height > 0 && banner.height < banner.contentHeight, `on its way: ${banner.height}`);
        findChild(banner, "roomGlide").resume();
        tryCompare(banner, "height", banner.contentHeight, 1000);
        tryCompare(place, "y", banner.contentHeight, 1000);
    }

    function test_a_change_of_kind_glides_from_the_old_height_to_the_new() {
        Prefs.motion = "on";
        banner.set("offline", true, { since: false });
        tryVerify(() => banner.height === banner.contentHeight, 2000);
        const before = banner.height;
        banner.set("halted", true, {});
        compare(banner.height, before, "it starts where the last state stood");
        tryCompare(findChild(banner, "roomGlide"), "running", false, 2000);
        compare(banner.height, banner.contentHeight);
        verify(banner.height !== before, "a time line makes it higher");
    }

    function test_a_halt_is_an_alert_and_other_states_are_said_politely() {
        banner.set("halted", true, {});
        compare(findChild(banner, "live").Accessible.role, Accessible.AlertMessage);
        banner.set("halted", false, {});
        banner.set("paused", true, {});
        compare(findChild(banner, "live").Accessible.role, Accessible.Notification);
        compare(findChild(banner, "live").Accessible.name, `paused ${banner.timeLine} Runs wait until you resume them.`);
    }

    function test_the_time_line_says_since_when_or_until_when_or_nothing_when_nobody_knows() {
        const twoOClock = new Date();
        twoOClock.setHours(14, 5, 0, 0);
        banner.set("paused", true, { since: twoOClock });
        compare(findChild(banner, "time").text, `since ${twoOClock.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)}`);
        banner.set("paused", false, {});
        const yesterday = new Date(twoOClock.getTime() - 24 * 3600 * 1000);
        banner.set("paused", true, { since: yesterday });
        compare(findChild(banner, "time").text, `since ${yesterday.toLocaleString(Qt.locale(), Locale.ShortFormat)}`, "with the day");
        banner.set("paused", false, {});
        banner.set("paused", true, { since: false });
        verify(!findChild(banner, "time").visible, "no time rather than a wrong one");
        banner.set("paused", false, {});
        banner.set("readonly", true, {});
        compare(findChild(banner, "time").text, "until 15:00");
    }

    function test_a_state_that_stays_on_keeps_its_start() {
        const twoOClock = new Date();
        twoOClock.setHours(14, 5, 0, 0);
        banner.set("paused", true, { since: twoOClock });
        const line = banner.timeLine;
        banner.set("paused", true, { since: new Date(), text: "Runs wait: 4 so far." });
        compare(banner.timeLine, line);
    }

    function test_the_remedy_runs_the_state_s_remedy_or_turns_the_state_off() {
        banner.set("paused", true, {});
        const remedy = findChild(banner, "remedy");
        verify(remedy.visible);
        compare(remedy.text, "resume");
        waitForRendering(banner);
        mouseClick(findChild(remedy, "box"));
        verify(!banner.isOn("paused"), "without a remedy it turns the state off");
        banner.remedy = name => {
            testCase.remedied = [...testCase.remedied, name];
        };
        banner.set("halted", true, {});
        waitForRendering(banner);
        mouseClick(findChild(remedy, "box"));
        compare(testCase.remedied, ["halted"]);
        verify(banner.isOn("halted"));
        banner.set("halted", false, {});
        banner.set("readonly", true, {});
        verify(!remedy.visible, "a state without a remedy shows none");
    }

    function test_a_state_that_ends_is_reported_as_a_toast_once_the_banner_has_gone() {
        Prefs.motion = "on";
        banner.set("paused", true, {});
        tryCompare(banner, "entry", 1, 1000);
        banner.set("paused", false, {});
        verify(banner.leaving);
        compare(toaster.open, null, "not while the banner leaves");
        tryVerify(() => toaster.open !== null, 1000);
        compare(toaster.open.text, "Runs resumed. The queue moves again.");
        verify(!banner.visible);
    }

    function test_a_state_that_starts_or_ends_beneath_a_more_severe_one_is_reported_as_a_toast() {
        banner.set("halted", true, {});
        banner.set("paused", true, {});
        compare(toaster.open.text, "Runs paused. The banner keeps showing “halted” until that ends.");
        banner.set("paused", false, {});
        compare(toaster.open.text, "Runs resumed. The banner keeps showing “halted” until that ends.");
        banner.set("offline", true, {});
        banner.set("halted", false, {});
        compare(banner.shown, "offline");
        compare(toaster.open.text, "The system runs again. Runs pick up where they stopped.", "the state that took over the banner says the halt ended");
    }

    function test_word_sentence_and_remedy_share_a_first_baseline() {
        banner.set("paused", true, {});
        const word = findChild(banner, "word");
        const sentence = findChild(banner, "sentence");
        const remedy = findChild(banner, "remedy");
        const wordBaseline = word.mapToItem(banner, 0, word.baselineOffset).y;
        compare(sentence.mapToItem(banner, 0, sentence.baselineOffset).y, wordBaseline);
        compare(remedy.mapToItem(banner, 0, remedy.baselineOffset).y, wordBaseline);
        compare(word.mapToItem(banner, 0, 0).x, Tokens.spaceXl);
        compare(sentence.mapToItem(banner, 0, 0).x, Tokens.spaceXl + Tokens.tileUnit + Tokens.spaceS, "the sentence starts on tile column 2");
        compare(remedy.mapToItem(banner, remedy.width, 0).x, banner.width - Tokens.spaceXl, "the remedy stands at the end");
        compare(word.font.pixelSize, Tokens.fluid(Tokens.fontSizeL, banner.placeWidth));
        compare(word.font.weight, Tokens.fontWeightLight);
    }

    function test_a_narrow_banner_puts_the_sentence_and_then_the_remedy_on_lines_of_their_own() {
        banner.set("paused", true, {});
        banner.width = 2 * Tokens.spaceXl + 3 * Tokens.tileUnit + 2 * Tokens.spaceS;
        const sentence = findChild(banner, "sentence");
        const remedy = findChild(banner, "remedy");
        compare(remedy.mapToItem(banner, 0, 0).x, Tokens.spaceXl, "the remedy wraps first");
        verify(remedy.mapToItem(banner, 0, 0).y > sentence.mapToItem(banner, 0, 0).y);
        banner.width = 2 * Tokens.spaceXl + Tokens.tileUnit + Tokens.spaceS + 2 * Tokens.tileUnit;
        compare(sentence.mapToItem(banner, 0, 0).x, Tokens.spaceXl, "then the sentence goes under the word");
        verify(sentence.mapToItem(banner, 0, 0).y > findChild(banner, "word").mapToItem(banner, 0, 0).y);
    }

    function test_the_remedy_s_focus_ring_takes_the_text_colour_on_a_status_fill() {
        banner.set("paused", true, {});
        const remedy = findChild(banner, "remedy");
        remedy.forceActiveFocus();
        const ring = findChild(remedy, "ring");
        verify(ring.visible);
        compare(ring.border.color, Tokens.color.textPrimary);
        banner.set("paused", false, {});
        banner.set("offline", true, {});
        remedy.forceActiveFocus();
        compare(ring.border.color, Tokens.color.focus, "on the neutral surface it keeps the focus colour");
    }

    function test_the_app_bar_follows_the_banner() {
        compare(banner.liveWord, "live");
        banner.set("paused", true, {});
        compare(banner.appbarState, "paused");
        compare(banner.liveWord, "paused");
        banner.set("halted", true, {});
        compare(banner.appbarState, "halted");
        banner.set("halted", false, {});
        banner.set("paused", false, {});
        banner.set("offline", true, {});
        compare(banner.appbarState, "");
        compare(banner.liveWord, "offline");
    }

    function test_under_reduced_motion_the_banner_comes_and_goes_at_once() {
        banner.set("offline", true, {});
        compare(banner.entry, 1);
        compare(banner.height, banner.contentHeight);
        banner.set("offline", false, {});
        verify(!banner.visible);
        compare(banner.height, 0);
        compare(toaster.open.text, "Back online. Changes are sent.");
    }

    function test_an_unknown_state_is_refused() {
        let refused = false;
        try {
            banner.set("melting", true, {});
        } catch (error) {
            refused = true;
        }
        verify(refused);
    }

    function test_the_banner_lies_below_toasts() {
        compare(banner.z, Tokens.layerBanner);
        verify(banner.z < toaster.z);
    }
}
