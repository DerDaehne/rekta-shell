import QtQuick
import QtTest
import State

TestCase {
    id: testCase

    name: "StatusWords"

    Component {
        id: wordsComponent

        StatusWords {}
    }

    function make(flags) {
        return createTemporaryObject(wordsComponent, testCase, flags);
    }

    function texts(model) {
        return model.deviations.map(word => word.word);
    }

    function test_when_all_is_normal_no_word_stands() {
        compare(make({}).deviations.length, 0);
    }

    function test_muted_and_do_not_disturb_are_neutral() {
        const model = make({ muted: true, doNotDisturb: true });
        compare(texts(model), ["stumm", "nicht stören"]);
        compare(model.deviations.map(word => word.status), ["", ""]);
    }

    function test_microphone_battery_and_offline_are_errors_before_the_neutral_words() {
        const model = make({ muted: true, doNotDisturb: true, offline: true, batteryLow: true, batteryPercent: 12 });
        compare(texts(model), ["akku 12 % · knapp", "offline", "stumm", "nicht stören"]);
        compare(model.deviations.map(word => word.status), ["error", "error", "", ""]);
    }

    function test_the_errors_keep_their_order() {
        const model = make({ microphoneInUse: true, batteryLow: true, batteryPercent: 9 });
        compare(texts(model), ["mikrofon an", "akku 9 % · knapp"]);
    }

    function test_an_open_microphone_and_a_shared_screen_take_the_error_colour_ahead_of_the_neutral_choices() {
        const model = make({ muted: true, doNotDisturb: true, microphoneInUse: true, screenShared: true });
        compare(texts(model), ["mikrofon an", "bildschirm geteilt", "stumm", "nicht stören"]);
        compare(model.deviations.map(word => word.status), ["error", "error", "", ""]);
    }

    function test_the_shared_screen_stands_second_in_the_error_colour_and_names_the_background_menu() {
        const model = make({ muted: true, batteryLow: true, batteryPercent: 9, microphoneInUse: true, screenShared: true });
        compare(texts(model), ["mikrofon an", "bildschirm geteilt", "akku 9 % · knapp", "stumm"]);
        compare(model.deviations[1].status, "error");
        compare(model.deviations[1].opens, "background");
        compare(model.deviations[1].name, "bildschirm geteilt, öffnet im hintergrund");
    }

    function test_the_count_has_the_error_square_when_the_hidden_word_is_the_shared_screen() {
        const model = make({ screenShared: true, muted: true });
        compare(model.more(model.deviations.slice(0, 1)).status, "error");
    }

    function test_a_word_opens_the_place_where_it_can_be_changed() {
        const model = make({ microphoneInUse: true, offline: true, muted: true, doNotDisturb: true, batteryLow: true });
        compare(model.deviations.map(word => word.opens), ["sound", "battery", "connections", "sound", "doNotDisturb"]);
    }

    function test_every_word_names_what_it_opens() {
        compare(make({ muted: true }).deviations[0].name, "stumm, öffnet ton");
        compare(make({ offline: true }).deviations[0].name, "offline, öffnet netz");
        compare(make({ doNotDisturb: true }).deviations[0].name, "nicht stören, öffnet nicht stören");
    }

    function test_the_battery_words_open_the_battery_s_level_by_the_name_the_tile_has() {
        compare(make({ batteryLow: true, batteryPercent: 5 }).deviations[0].name, "akku 5 % · knapp, öffnet akku");
        const note = make({ batteryNote: "akku 64 % · lädt" }).deviations[0];
        compare(note.name, "akku 64 % · lädt, öffnet akku");
        compare(note.opens, "battery");
    }

    function test_the_neutral_battery_word_has_no_status_and_stands_after_the_errors_and_before_the_choices() {
        const model = make({ muted: true, doNotDisturb: true, offline: true, microphoneInUse: true, batteryNote: "akku 64 %" });
        compare(texts(model), ["mikrofon an", "offline", "akku 64 %", "stumm", "nicht stören"]);
        compare(model.deviations.map(word => word.status), ["error", "error", "", "", ""]);
    }

    function test_the_keys_put_the_neutral_battery_word_where_the_deviations_do() {
        const model = make({ muted: true, offline: true, batteryNote: "akku 64 %" });
        compare(model.deviations.map(word => word.key), model.keys.filter(key => ["offline", "batteryNote", "muted"].includes(key)));
    }

    function test_a_nearly_full_disk_is_a_warning_after_the_errors_and_before_the_neutral_words() {
        const model = make({ muted: true, offline: true, storageFull: true, batteryNote: "akku 64 %" });
        compare(texts(model), ["offline", "speicher", "akku 64 %", "stumm"]);
        compare(model.deviations.map(word => word.status), ["error", "warning", "", ""]);
        compare(model.deviations.map(word => word.key), model.keys.filter(key => ["offline", "storage", "batteryNote", "muted"].includes(key)));
    }

    function test_the_storage_word_opens_the_remedy_of_the_banner_by_the_name_the_banner_has() {
        const word = make({ storageFull: true }).deviations[0];
        compare(word.opens, "storage");
        compare(word.name, "speicher, öffnet belegung");
    }

    function test_the_storage_word_says_why_it_cannot_act_once_the_notice_is_closed() {
        compare(make({ storageFull: true, storageRemedy: true }).deviations[0].reason, "");
        compare(make({ storageFull: true, storageRemedy: false }).deviations[0].reason, "Die Meldung dazu ist geschlossen.");
        compare(make({ offline: true }).deviations[0].reason, undefined, "a word without a remedy to lose has no reason");
    }

    function test_the_count_has_the_warning_square_when_only_warnings_are_in_it() {
        const model = make({ storageFull: true, muted: true });
        compare(model.more(model.deviations).status, "warning");
        compare(model.more(model.deviations.slice(1)).status, "", "the rest are choices");
        const mixed = make({ offline: true, storageFull: true });
        compare(mixed.more(mixed.deviations).status, "error", "an error outranks a warning");
    }

    function test_the_count_of_the_rest_opens_the_controls_at_the_top() {
        const model = make({ muted: true, doNotDisturb: true });
        const more = model.more(model.deviations);
        compare(more.word, "+2");
        compare(more.opens, "");
        compare(more.name, "+2, öffnet steuerung");
    }

    function test_the_count_has_the_error_square_when_a_hidden_word_is_an_error() {
        const model = make({ offline: true, muted: true, doNotDisturb: true });
        compare(model.more(model.deviations.slice(1)).status, "", "the rest are choices");
        compare(model.more(model.deviations).status, "error");
        compare(model.more(model.deviations.slice(0, 1)).status, "error");
    }

    function test_the_keys_cover_every_word_that_can_stand() {
        const model = make({ microphoneInUse: true, screenShared: true, batteryLow: true, batteryNote: "akku 64 %", offline: true, muted: true, doNotDisturb: true });
        for (const word of model.deviations.concat([model.more(model.deviations)]))
            verify(model.keys.includes(word.key), word.key);
    }
}
