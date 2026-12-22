pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import State
import "ContactSheets.js" as ContactSheets

TestCase {
    id: testCase

    name: "SystemBanner"
    visible: true
    when: windowShown
    width: 1000
    height: 700

    property var remedied: []
    property int leakedKeys: 0
    property Item scene
    property Banner banner
    property Toaster toaster
    property SystemBanners model

    Component {
        id: sceneComponent

        Item {
            width: 1000
            height: 700

            Keys.onPressed: event => testCase.leakedKeys++

            SystemBanners {
                id: lights

                objectName: "model"
                batteryPercent: 4
                storageText: "Root is running out of space (180 MiB free)."
            }

            Banner {
                objectName: "banner"
                width: parent.width
                toaster: toasts
                order: lights.order
                bannerStates: lights.states
                remedy: name => testCase.remedied = [...testCase.remedied, name]
            }

            Toaster {
                id: toasts

                objectName: "toaster"
                width: parent.width
                y: 300
            }
        }
    }

    Component {
        id: statusWordsComponent

        StatusWords {}
    }

    Component {
        id: unmappedComponent

        Item {
            visible: false

            SystemBanners {
                id: lights2

                objectName: "lights"
            }

            Banner {
                objectName: "inside"
                width: 1000
                order: lights2.order
                bannerStates: lights2.states
            }
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "off";
        remedied = [];
        leakedKeys = 0;
        scene = createTemporaryObject(sceneComponent, testCase);
        banner = findChild(scene, "banner");
        toaster = findChild(scene, "toaster");
        model = findChild(scene, "model");
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.theme = "system";
    }

    function turn(changes) {
        Object.assign(model, changes);
        model.apply(banner);
    }

    function test_nothing_shows_while_no_state_stands() {
        model.apply(banner);
        compare(banner.shown, "");
        verify(!banner.visible);
    }

    function test_the_battery_comes_before_offline_and_offline_before_storage() {
        turn({ storageFull: true });
        compare(banner.shown, "storage");
        turn({ offline: true });
        compare(banner.shown, "offline");
        turn({ batteryCritical: true });
        compare(banner.shown, "battery");
    }

    function test_each_state_speaks_german_in_its_status_colour() {
        turn({ batteryCritical: true });
        compare(banner.word, "akku");
        compare(banner.sentence, "Noch 4 %. Schließ das Netzteil an.");
        compare(banner.status, "error");
        compare(banner.actionLabel, "akku");
        turn({ batteryCritical: false, offline: true });
        compare([banner.word, banner.sentence, banner.status, banner.actionLabel], ["offline", "Keine Verbindung zum Netz.", "error", "netz"]);
        turn({ offline: false, storageFull: true, storageRemedy: true });
        compare([banner.word, banner.sentence, banner.status, banner.actionLabel], ["speicher", "Root is running out of space (180 MiB free).", "warning", "belegung ansehen"]);
    }

    function test_the_storage_remedy_stays_but_refuses_and_says_why_once_the_notice_is_gone() {
        const remedy = findChild(banner, "remedy");
        turn({ storageFull: true, storageRemedy: true });
        compare([remedy.visible, remedy.disabled, remedy.text], [true, false, "belegung ansehen"]);
        turn({ storageRemedy: false });
        compare([banner.word, banner.sentence, remedy.visible, remedy.text], ["speicher", "Root is running out of space (180 MiB free).", true, "belegung ansehen"]);
        verify(remedy.disabled);
        compare(findChild(remedy, "why").text, "Die Meldung dazu ist geschlossen.");
        compare(remedy.Accessible.description, "Die Meldung dazu ist geschlossen.");
    }

    function test_a_press_on_the_refusing_storage_remedy_does_nothing_and_takes_the_keys() {
        const remedy = findChild(banner, "remedy");
        turn({ storageFull: true });
        mouseClick(remedy);
        remedy.forceActiveFocus();
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Space);
        compare(remedied, []);
        compare(leakedKeys, 0, "the keys do not fall through to the banner");
    }

    function test_the_reason_beside_the_remedy_takes_the_primary_ink_on_the_status_fill_in_each_theme() {
        const inks = { light: Tokens.light.textPrimary, dark: Tokens.dark.textPrimary };
        turn({ storageFull: true });
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            compare(findChild(findChild(banner, "remedy"), "why").color, inks[theme], theme);
        }
    }

    function test_the_storage_banner_keeps_its_height_when_the_notice_closes_and_comes_back() {
        for (const width of [1000, 400]) {
            banner.width = width;
            turn({ storageFull: true, storageRemedy: true });
            const height = banner.contentHeight;
            const sentenceY = findChild(banner, "sentence").y;
            turn({ storageRemedy: false });
            compare(banner.contentHeight, height, `closed at ${width}`);
            compare(findChild(banner, "sentence").y, sentenceY);
            turn({ storageRemedy: true });
            compare(banner.contentHeight, height, `back at ${width}`);
        }
    }

    function test_the_storage_remedy_acts_again_once_the_notice_is_back() {
        turn({ storageFull: true });
        turn({ storageRemedy: true });
        mouseClick(findChild(banner, "remedy"));
        compare(remedied, ["storage"]);
    }

    function test_the_time_line_says_seit() {
        turn({ offline: true });
        verify(findChild(banner, "time").text.startsWith("seit "));
    }

    function test_a_state_under_a_heavier_one_is_told_in_a_toast_that_says_the_banner_keeps_showing() {
        turn({ batteryCritical: true });
        turn({ offline: true });
        compare(toaster.open.text, "Verbindung verloren. Das Banner zeigt weiter „akku“, bis das endet.");
        turn({ offline: false });
        compare(toaster.open.text, "Wieder verbunden. Das Banner zeigt weiter „akku“, bis das endet.");
        compare(banner.shown, "battery");
    }

    function test_a_state_that_ends_stays_in_the_banner_until_it_ends_and_is_then_told_by_a_toast() {
        turn({ storageFull: true });
        turn({ storageFull: false });
        compare(banner.shown, "");
        compare(toaster.open.text, "Wieder genug Speicher frei.");
    }

    function test_the_lighter_state_takes_over_when_the_heavier_one_ends() {
        turn({ batteryCritical: true, offline: true });
        turn({ batteryCritical: false });
        compare(banner.shown, "offline");
        compare(toaster.open.text, "Akku nicht mehr kritisch.");
    }

    function test_the_battery_sentence_follows_the_percentage_in_place() {
        turn({ batteryCritical: true });
        const started = findChild(banner, "time").text;
        turn({ batteryPercent: 3 });
        compare(banner.sentence, "Noch 3 %. Schließ das Netzteil an.");
        compare(findChild(banner, "time").text, started, "its start stays");
    }

    function test_the_remedy_calls_its_target_and_leaves_the_state_on() {
        turn({ batteryCritical: true });
        banner.runRemedy();
        compare(remedied, ["battery"]);
        verify(banner.isOn("battery"));
        compare(banner.shown, "battery");
    }

    function test_the_window_maps_from_the_banners_own_state_also_while_the_window_is_unmapped() {
        const unmapped = createTemporaryObject(unmappedComponent, testCase);
        const inside = findChild(unmapped, "inside");
        const lights = findChild(unmapped, "lights");
        verify(!lights.shows(inside, false));
        lights.batteryCritical = true;
        lights.apply(inside);
        verify(!inside.visible, "the banner is not visible, as in a window that is not mapped");
        verify(lights.shows(inside, false), "the window still maps");
        lights.batteryCritical = false;
        lights.apply(inside);
        verify(!lights.shows(inside, false));
    }

    function test_the_zone_is_the_banners_height_while_a_state_stands_and_none_over_a_full_screen_window() {
        compare(model.zone(banner, false), 0);
        turn({ offline: true });
        compare(model.zone(banner, false), banner.contentHeight);
        verify(banner.contentHeight > 0);
        compare(model.zone(banner, true), 0);
    }

    function test_the_places_the_remedies_open_are_in_the_controls_panel() {
        compare(model.places, { battery: "battery", offline: "connections" });
    }

    // The remedy names the place it opens, as the status word of the same state does.
    function test_the_offline_remedy_is_named_netz_for_the_place_it_opens_as_the_status_word_names_it() {
        const words = createTemporaryObject(statusWordsComponent, testCase, { offline: true });
        turn({ offline: true });
        compare(banner.actionLabel, "netz");
        compare(words.deviations[0].opens, model.places.offline, "both open the same place");
        compare(words.deviations[0].name, `offline, öffnet ${banner.actionLabel}`);
    }

    function test_the_battery_remedy_is_named_akku_for_the_place_it_opens_as_the_status_word_names_it() {
        const words = createTemporaryObject(statusWordsComponent, testCase, { batteryLow: true, batteryPercent: 4 });
        turn({ batteryCritical: true });
        compare(words.deviations[0].opens, model.places.battery, "both open the same place");
        compare(words.deviations[0].name, `akku 4 % · knapp, öffnet ${banner.actionLabel}`);
    }

    function test_over_a_full_screen_window_only_the_battery_shows() {
        turn({ offline: true });
        verify(!model.mayShow(banner.word, true));
        verify(model.mayShow(banner.word, false));
        turn({ batteryCritical: true });
        verify(model.mayShow(banner.word, true));
        turn({ batteryCritical: false });
        verify(!model.mayShow(banner.word, true), "offline waits again");
    }

    function hideButton() {
        return findChild(banner, "hide");
    }

    function pressHide() {
        const hide = hideButton();
        verify(hide.visible, "the × stands");
        mouseClick(hide);
    }

    function test_offline_and_storage_have_a_quiet_hide_button_named_ausblenden_after_the_remedy() {
        const remedy = findChild(banner, "remedy");
        for (const changes of [{ offline: true }, { offline: false, storageFull: true }]) {
            turn(changes);
            const hide = hideButton();
            verify(hide.visible, banner.shown);
            compare([hide.variant, hide.icon, hide.label, hide.Accessible.name, hide.tip], ["quiet", "close", "ausblenden", "ausblenden", "ausblenden"]);
            compare(hide.x, remedy.x + remedy.width + Tokens.spaceS, "right after the remedy");
            verify(hide.x + hide.width <= banner.width - banner.padX + 0.5);
        }
    }

    function test_the_critical_battery_is_never_hideable() {
        turn({ batteryCritical: true });
        verify(!hideButton().visible);
        banner.hide();
        compare(banner.shown, "battery");
        verify(!banner.isHidden("battery"));
    }

    function test_the_hide_button_stands_beside_the_remedy_on_a_narrow_banner_too() {
        banner.width = 400;
        turn({ offline: true });
        const remedy = findChild(banner, "remedy");
        compare(hideButton().x, remedy.x + remedy.width + Tokens.spaceS);
        compare(hideButton().y, remedy.y);
    }

    function test_hiding_folds_the_banner_and_gives_its_room_back_while_the_state_stays_on() {
        turn({ offline: true });
        verify(model.zone(banner, false) > 0);
        pressHide();
        compare(banner.shown, "");
        compare(model.zone(banner, false), 0);
        verify(banner.isOn("offline"));
        verify(banner.isHidden("offline"));
        tryVerify(() => !banner.visible, 2000);
    }

    function test_the_banner_leaves_with_its_own_motion_when_hidden() {
        Prefs.motion = "system";
        turn({ offline: true });
        tryVerify(() => !findChild(banner, "passage").arriving);
        pressHide();
        verify(banner.leaving, "the leave runs");
        verify(banner.visible);
        compare(model.zone(banner, false), 0, "the room goes at once");
        verify(model.shows(banner, false), "the window stays mapped until it has gone");
        tryVerify(() => !banner.leaving, 2000);
        verify(!model.shows(banner, false));
    }

    // A window that is not mapped has no width.
    function test_in_a_window_as_wide_as_it_is_mapped_the_banner_never_grows_on_its_way_out() {
        Prefs.motion = "on";
        banner.width = Qt.binding(() => banner.visible ? testCase.width : 0);
        const heights = [];
        banner.heightChanged.connect(() => heights.push(banner.height));
        for (const goes of [() => banner.hide(), () => turn({ storageFull: false })]) {
            turn({ storageFull: false });
            turn({ storageFull: true, storageRemedy: true });
            tryVerify(() => banner.entry === 1 && banner.height === banner.contentHeight, 2000);
            const whole = banner.height;
            heights.length = 0;
            goes();
            verify(banner.leaving);
            tryVerify(() => !banner.leaving, 2000);
            verify(Math.max(...heights) <= whole, `${whole} px, then up to ${Math.max(...heights)}`);
            compare(banner.height, 0);
        }
    }

    function test_the_status_word_keeps_saying_a_hidden_state() {
        const words = createTemporaryObject(statusWordsComponent, testCase, { offline: true, storageFull: true });
        turn({ offline: true });
        pressHide();
        compare(words.deviations.map(word => word.word), ["offline", "speicher"]);
        verify(banner.isOn("offline"), "it keeps stopping what a state stops");
    }

    function test_a_hidden_state_that_ends_is_told_by_a_toast_and_starts_again_with_its_banner() {
        turn({ offline: true });
        pressHide();
        turn({ offline: false });
        compare(toaster.open.text, "Wieder verbunden.");
        verify(!banner.isHidden("offline"));
        turn({ offline: true });
        compare(banner.shown, "offline");
        verify(hideButton().visible);
        verify(model.zone(banner, false) > 0);
    }

    function test_a_new_shell_shows_the_banner_again() {
        turn({ offline: true });
        pressHide();
        scene.destroy();
        scene = createTemporaryObject(sceneComponent, testCase);
        banner = findChild(scene, "banner");
        model = findChild(scene, "model");
        turn({ offline: true });
        compare(banner.shown, "offline");
    }

    function test_the_banner_shows_the_most_severe_state_that_is_not_hidden() {
        turn({ offline: true, storageFull: true });
        const told = toaster.open?.text;
        pressHide();
        compare(banner.shown, "storage", "the lighter state takes the banner");
        compare(toaster.open?.text, told, "nothing new to report: no state ended");
        turn({ batteryCritical: true });
        compare(banner.shown, "battery", "a heavier state that starts takes it");
        turn({ batteryCritical: false });
        compare(banner.shown, "storage");
        pressHide();
        compare(banner.shown, "");
        verify(banner.isOn("offline") && banner.isOn("storage"));
    }

    function test_a_state_that_starts_under_a_hidden_one_takes_the_banner() {
        turn({ offline: true });
        pressHide();
        turn({ storageFull: true });
        compare(banner.shown, "storage");
        turn({ storageFull: false });
        compare(banner.shown, "");
        verify(banner.isHidden("offline"), "offline stays hidden");
    }

    function test_a_critical_battery_over_a_hidden_state_leaves_it_hidden_when_it_ends() {
        turn({ offline: true });
        pressHide();
        turn({ batteryCritical: true });
        turn({ batteryCritical: false });
        compare(banner.shown, "");
        compare(toaster.open.text, "Akku nicht mehr kritisch.");
    }

    function test_hiding_is_said_politely_in_rektas_words_once_the_banner_has_gone() {
        const said = createTemporaryObject(spyComponent, testCase, { target: banner, signalName: "hiddenAnnounced" });
        turn({ offline: true });
        pressHide();
        compare(said.count, 1);
        compare(said.signalArguments[0][0], "offline ausgeblendet. Die App-Leiste zeigt es weiter, bis es endet.");
        turn({ storageFull: true });
        pressHide();
        compare(said.signalArguments[1][0], "speicher ausgeblendet. Die App-Leiste zeigt es weiter, bis es endet.");
    }

    function test_the_end_of_a_state_is_not_said_as_hidden() {
        const said = createTemporaryObject(spyComponent, testCase, { target: banner, signalName: "hiddenAnnounced" });
        turn({ offline: true });
        turn({ offline: false });
        compare(said.count, 0);
    }

    function test_hiding_returns_the_focus_to_the_control_that_raised_the_state() {
        const opener = createTemporaryObject(openerComponent, scene);
        banner.set("offline", true, { from: opener });
        hideButton().forceActiveFocus();
        verify(hideButton().activeFocus);
        banner.hide();
        verify(opener.activeFocus, "the opener has the focus");
    }

    function test_another_state_taking_the_banner_returns_the_focus_from_the_hide_button_that_goes() {
        const opener = createTemporaryObject(openerComponent, scene);
        banner.set("offline", true, { from: opener });
        hideButton().forceActiveFocus();
        verify(hideButton().activeFocus);
        banner.set("battery", true, { from: opener });
        compare(banner.shown, "battery");
        verify(opener.activeFocus);
    }

    function test_a_state_counted_in_the_bars_rest_offers_no_hide_button_until_the_bar_says_its_word() {
        const opener = createTemporaryObject(openerComponent, scene);
        banner.barWords = ["offline"];
        banner.set("offline", true, { from: opener });
        verify(hideButton().visible);
        hideButton().forceActiveFocus();
        banner.barWords = ["mikrofon an", "bildschirm geteilt"];
        verify(!hideButton().visible, "offline sits in +N: no ×");
        verify(opener.activeFocus, "the × that goes sends the focus back");
        banner.hide();
        compare(banner.shown, "offline", "not hidden while the bar does not say it");
        banner.barWords = ["mikrofon an", "offline"];
        verify(hideButton().visible);
        pressHide();
        compare(banner.shown, "");
    }

    function test_hiding_is_offered_only_where_the_banner_shows_and_the_bar_says_the_word() {
        verify(!model.mayHide(banner, false), "no state");
        banner.barWords = ["offline"];
        turn({ offline: true });
        verify(model.mayHide(banner, false));
        verify(!model.mayHide(banner, true), "not over a full-screen window");
        banner.barWords = ["mikrofon an", "bildschirm geteilt"];
        verify(!model.mayHide(banner, false), "the word sits in +N");
        banner.barWords = ["offline"];
        turn({ batteryCritical: true });
        verify(!model.mayHide(banner, false), "the battery is never hidden");
        verify(!model.mayHide(banner, true));
    }

    function test_a_hidden_state_leaves_the_full_screen_rule_alone() {
        turn({ offline: true, batteryCritical: true });
        verify(model.mayShow("akku", true));
        verify(!model.mayShow("offline", true));
    }

    Component {
        id: openerComponent

        FocusScope {
            width: 10
            height: 10
            activeFocusOnTab: true
        }
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    function test_contact_sheet() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const sheet = createTemporaryObject(sheetComponent, testCase);
            waitForRendering(sheet);
            wait(Tokens.durationShort + 100);
            grabImage(sheet).save(`systembanner-sheet-${theme}.png`);
        }
    }

    Component {
        id: sheetComponent

        Rectangle {
            width: 1000
            height: 700
            color: Tokens.color.bg

            SystemBanners {
                id: sheetLights

                batteryPercent: 4
                storageText: "Root is running out of space (180 MiB free)."
            }

            Column {
                width: parent.width
                spacing: Tokens.spaceXl

                Repeater {
                    model: sheetLights.order

                    Banner {
                        required property string modelData

                        width: parent.width
                        order: sheetLights.order
                        bannerStates: sheetLights.states
                        sinceWord: sheetLights.sinceWord
                        Component.onCompleted: set(modelData, true, { since: new Date(2026, 9, 30, 14, 5), text: sheetLights.sentences[modelData] })
                    }
                }
            }
        }
    }
}
