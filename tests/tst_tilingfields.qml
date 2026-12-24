pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Settings
import SettingsApp

TestCase {
    id: testCase

    name: "TilingFields"
    visible: true
    when: windowShown
    width: 500
    height: 900

    readonly property string optionOn: "[Plugins]\nkrohnkiteEnabled=true\n"
    readonly property string ownLayouts: "[Script-krohnkite]\nscreenDefaultLayout=:spiral\n"

    property var fields: null
    property int writes: 0

    Component {
        id: fieldsComponent

        TilingFields {
            id: inner

            width: 388
            settings: Layers {
                writable: true
                onWriteRequested: text => {
                    testCase.writes++;
                    inner.settings.userText = text;
                }
            }
            facts: testCase.facts({})
            faultReason: settings.faultWord
        }
    }

    function facts(changes: var): var {
        return Object.assign({ installed: true, kwinrc: "", option: optionOn, shortcut: "Super+U", inRekta: true }, changes);
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        writes = 0;
        fields = createTemporaryObject(fieldsComponent, testCase);
    }

    function control(name: string): var {
        return findChild(fields, name);
    }

    function written(): var {
        return JSON.parse(fields.settings.userText);
    }

    // The words of a notice, "" while it does not show.
    function said(name: string): string {
        const notice = control(name);
        return notice.visible ? notice.text : "";
    }

    function presetOf(name: string, choices: string): string {
        return fields.tilingState.presetOf(name, fields[choices]);
    }

    function wordsOf(name: string): var {
        return control(name).options.map(option => option.text);
    }

    function choose(name: string, word: string) {
        control(name).choose(wordsOf(name).indexOf(word));
    }

    function test_without_a_choice_the_fields_show_what_the_shell_does_and_nothing_is_written() {
        verify(control("tiling").checked);
        compare(wordsOf("tilingWide"), ["eins groß links", "alle nebeneinander", "nicht kacheln"]);
        compare(wordsOf("tilingTall"), ["eins groß oben", "immer halbieren", "nicht kacheln"]);
        compare(control("tilingWide").currentText, "eins groß links");
        compare(control("tilingTall").currentText, "eins groß oben");
        compare(Array.from(control("tilingGap").options), ["kein", "schmal", "breit"]);
        compare(control("tilingGap").currentIndex, 0);
        for (const name of ["notInstalled", "notInRekta", "ownLayouts", "unknownLayouts"])
            compare(said(name), "", name);
        verify(!control("ownValues").visible);
        compare(writes, 0);
    }

    function test_each_arrangement_writes_its_own_key_alone_data() {
        return [
            { tag: "columns", field: "tilingWide", word: "alle nebeneinander" },
            { tag: "free", field: "tilingWide", word: "nicht kacheln" },
            { tag: "halves", field: "tilingTall", word: "immer halbieren" },
            { tag: "free", field: "tilingTall", word: "nicht kacheln" }
        ];
    }

    function test_each_arrangement_writes_its_own_key_alone(data) {
        choose(data.field, data.word);
        compare(written(), { version: 1, [data.field]: data.tag });
        compare(control(data.field).currentText, data.word);
    }

    function test_the_gap_and_the_toggle_write_their_keys() {
        control("tilingGap").choose(2);
        compare(written(), { version: 1, tilingGap: "wide" });
        compare(control("tilingGap").currentIndex, 2);
        control("tiling").activate();
        compare(written().tiling, "off");
        verify(!control("tiling").checked);
        control("tiling").activate();
        compare(written().tiling, "on");
        verify(control("tiling").checked);
    }

    function test_a_switch_by_the_shortcut_shows_in_the_field() {
        choose("tilingWide", "alle nebeneinander");
        fields.settings.userText = '{"tilingWide":"left"}';
        compare(control("tilingWide").currentText, "eins groß links");
    }

    function test_the_toggle_shows_whether_windows_tile_data() {
        const off = "[Plugins]\nkrohnkiteEnabled=false\n";
        return [
            { tag: "option on", option: optionOn, kwinrc: "", user: "", on: true },
            { tag: "no option", option: "", kwinrc: "", user: "", on: false },
            { tag: "own off over the option", option: optionOn, kwinrc: off, user: "", on: false },
            { tag: "own on alone", option: "", kwinrc: optionOn, user: "", on: true },
            { tag: "chosen off over own on", option: "", kwinrc: optionOn, user: '{"tiling":"off"}', on: false },
            { tag: "chosen on over own off", option: "", kwinrc: off, user: '{"tiling":"on"}', on: true }
        ];
    }

    function test_the_toggle_shows_whether_windows_tile(data) {
        fields.facts = facts({ option: data.option, kwinrc: data.kwinrc });
        fields.settings.userText = data.user;
        compare(control("tiling").checked, data.on);
    }

    function test_the_toggle_says_that_its_value_comes_from_the_persons_kwinrc_until_one_is_chosen() {
        fields.facts = facts({ kwinrc: optionOn });
        verify(said("ownTiling").includes("aus deiner kwinrc und gilt in Plasma und hier"), said("ownTiling"));
        fields.facts = facts({ kwinrc: optionOn + ownLayouts });
        compare([said("ownTiling"), said("ownLayouts") !== ""], ["", true], "where it comes from is said once");
        fields.facts = facts({ kwinrc: optionOn });
        control("tiling").activate();
        compare(said("ownTiling"), "");
    }

    function test_own_arrangements_are_named_in_both_fields_and_what_a_choice_does_to_them_is_said_before_it() {
        fields.facts = facts({ kwinrc: ownLayouts });
        for (const name of ["tilingWide", "tilingTall"])
            compare(control(name).currentText, "aus deiner kwinrc", name);
        const hint = said("ownLayouts");
        verify(hint.includes("in Plasma und hier"), hint);
        verify(hint.includes("oder drückst du Super+U"), hint);
        verify(hint.includes("für beide Formate"), hint);
        control("tilingWide").choose(0);
        compare(writes, 0, "to stay with the own ones chooses nothing");
    }

    function test_choosing_for_one_format_ends_the_own_arrangements_for_both_and_the_way_back_brings_them_again() {
        fields.facts = facts({ kwinrc: ownLayouts });
        choose("tilingTall", "immer halbieren");
        compare(written(), { version: 1, tilingTall: "halves" });
        compare(control("tilingTall").currentText, "immer halbieren");
        compare(control("tilingWide").currentText, "eins groß links");
        compare(wordsOf("tilingWide").length, 3, "the own ones are no option any more");
        compare(said("ownLayouts"), "");
        compare(presetOf("tilingTall", "tallChoices"), "", "the way back leads to the own ones, not to the default");
        verify(control("ownValues").visible);
        control("ownValues").clicked();
        compare(written(), { version: 1 });
        compare(control("tilingWide").currentText, "aus deiner kwinrc");
        verify(!control("ownValues").visible);
    }

    function test_the_way_back_takes_every_choice_of_tiling_and_no_other_setting_and_keeps_the_focus() {
        fields.facts = facts({ kwinrc: ownLayouts });
        fields.settings.userText = '{"version":1,"density":"compact","tiling":"off","tilingWide":"free","tilingTall":"top","tilingGap":"wide","futureKey":[1]}';
        control("ownValues").forceActiveFocus();
        control("ownValues").clicked();
        compare(written(), { version: 1, density: "compact", futureKey: [1] });
        verify(control("tiling").activeFocus);
    }

    function test_without_own_values_there_is_no_way_back_to_them_and_the_nix_default_is_named() {
        fields.settings.defaultsText = '{"tilingWide":"columns"}';
        compare(control("tilingWide").currentText, "alle nebeneinander");
        choose("tilingWide", "nicht kacheln");
        verify(!control("ownValues").visible);
        compare(presetOf("tilingWide", "wideChoices"), "alle nebeneinander");
    }

    function test_arrangements_of_the_nix_configuration_are_named_as_such() {
        fields.facts = facts({ option: optionOn + ownLayouts });
        compare(control("tilingWide").currentText, "aus deiner Nix-Konfiguration");
        verify(said("ownLayouts").startsWith("In deiner Nix-Konfiguration"));
        verify(!said("ownLayouts").includes("Plasma"));
    }

    function test_an_own_gap_leaves_the_segments_open_and_the_hint_names_where_it_comes_from() {
        fields.facts = facts({ kwinrc: "[Script-krohnkite]\nscreenGapTop=9\n" });
        compare(control("tilingGap").currentIndex, -1);
        compare(said("ownGap"), "Zurzeit gilt der Abstand aus deiner kwinrc.");
        control("tilingGap").forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(written().tilingGap, "none");
        compare(said("ownGap"), "");
    }

    function test_an_unknown_name_in_the_own_kwinrc_is_told_with_what_holds_instead_data() {
        return [
            { tag: "nothing else", line: ":btree", words: "„btree“ kennt das Kacheln nicht, es gilt „eins groß links“." },
            { tag: "another entry", line: "TALL:btree,:columns", words: "„btree“ kennt das Kacheln nicht, es gilt „alle nebeneinander“." },
            { tag: "one without a word", line: "TALL:btree,:spiral", words: "„btree“ kennt das Kacheln nicht, der Eintrag zählt nicht." }
        ];
    }

    function test_an_unknown_name_in_the_own_kwinrc_is_told_with_what_holds_instead(data) {
        fields.facts = facts({ kwinrc: `[Script-krohnkite]\nscreenDefaultLayout=${data.line}\n` });
        compare(said("unknownLayouts"), data.words);
        choose("tilingWide", "alle nebeneinander");
        compare(said("unknownLayouts"), "", "once chosen here, the own line no longer counts");
    }

    function test_without_tiling_installed_every_field_is_locked_with_the_reason_and_the_way_for_both_systems() {
        fields.facts = facts({ installed: false, inRekta: false, option: "" });
        compare(said("notInRekta"), "", "nothing chosen here counts before it is installed");
        for (const name of ["tiling", "tilingWide", "tilingTall", "tilingGap"])
            compare(control(name).disabledReason, "kacheln ist nicht installiert", name);
        verify(said("notInstalled").includes("programs.rekta-shell.tiling.enable"));
        verify(said("notInstalled").includes("rekta-update --tiling"));
        control("tiling").activate();
        control("tilingGap").choose(1);
        control("tilingWide").open();
        verify(!control("tilingWide").expanded);
        compare(writes, 0);
    }

    function test_a_file_that_cannot_be_written_locks_every_field_and_the_way_back() {
        ignoreWarning(/settings.json holds no JSON object/);
        fields.settings.userText = "{ not json";
        for (const name of ["tiling", "tilingWide", "tilingTall", "tilingGap", "ownValues"])
            compare(control(name).disabledReason, "datei nicht lesbar", name);
        verify(!fields.settings.forget(["tiling"]));
        compare(writes, 0);
    }

    function test_opened_in_plasma_it_says_when_a_choice_counts_and_still_takes_one() {
        fields.facts = facts({ inRekta: false });
        verify(said("notInRekta").includes("ab der nächsten rekta-Sitzung"));
        choose("tilingWide", "alle nebeneinander");
        compare(written().tilingWide, "columns");
    }

    function shortcutOf(format: string): string {
        return fields.tilingState.shortcutSays(format).trim();
    }

    function test_a_shortcut_is_told_as_bound_with_the_arrangement_it_switches_each_format_to() {
        fields.facts = facts({ shortcut: "Ctrl+Alt+K" });
        compare(shortcutOf("tilingWide"), "Ctrl+Alt+K wechselt zu „alle nebeneinander“.");
        compare(shortcutOf("tilingTall"), "Ctrl+Alt+K wechselt zu „immer halbieren“.");
        choose("tilingWide", "alle nebeneinander");
        compare(shortcutOf("tilingWide"), "Ctrl+Alt+K wechselt zu „eins groß links“.");
        choose("tilingWide", "nicht kacheln");
        compare(shortcutOf("tilingWide"), "", "a format whose windows float has nothing to switch");
        compare(said("missingShortcut"), "");
    }

    function test_an_unbound_shortcut_is_shown_as_missing_while_a_format_tiles() {
        fields.facts = facts({ shortcut: "", kwinrc: ownLayouts });
        compare(said("missingShortcut"), "Für den Wechsel zwischen den Anordnungen ist noch keine Taste gesetzt. Du setzt sie in den Systemeinstellungen unter „Kurzbefehle“.");
        verify(!said("ownLayouts").includes("drückst"), said("ownLayouts"));
        choose("tilingWide", "nicht kacheln");
        verify(said("missingShortcut") !== "", "the tall format still switches");
        compare(shortcutOf("tilingTall"), "");
        choose("tilingTall", "nicht kacheln");
        compare(said("missingShortcut"), "");
    }

    function test_over_own_arrangements_the_shortcut_is_told_once_with_what_it_does_to_them() {
        fields.facts = facts({ kwinrc: ownLayouts });
        verify(said("ownLayouts").includes("Super+U"));
        compare(shortcutOf("tilingWide"), "");
    }

    function test_the_shortcut_is_not_told_where_it_switches_nothing_data() {
        return [
            { tag: "off", changes: {}, user: '{"tiling":"off"}' },
            { tag: "not installed", changes: { installed: false }, user: "" },
            { tag: "in plasma", changes: { inRekta: false }, user: "" }
        ];
    }

    function test_the_shortcut_is_not_told_where_it_switches_nothing(data) {
        fields.facts = facts(Object.assign({ kwinrc: ownLayouts }, data.changes));
        fields.settings.userText = data.user;
        compare(shortcutOf("tilingWide"), "");
        fields.facts = facts(Object.assign({ shortcut: "", kwinrc: ownLayouts }, data.changes));
        compare(said("missingShortcut"), "");
        verify(said("ownLayouts") !== "");
        verify(!said("ownLayouts").includes("drückst"), said("ownLayouts"));
    }

    function test_an_own_gap_alone_has_a_way_back_to_it() {
        fields.facts = facts({ kwinrc: "[Script-krohnkite]\nscreenGapTop=9\n" });
        control("tilingGap").choose(2);
        verify(control("ownValues").visible);
    }

    function test_a_gap_of_the_nix_configuration_holds_and_is_named_as_such() {
        fields.facts = facts({ option: optionOn + "[Script-krohnkite]\nscreenGapTop=9\n" });
        compare(control("tilingGap").currentIndex, -1);
        compare(said("ownGap"), "Zurzeit gilt der Abstand aus deiner Nix-Konfiguration.");
    }

    function test_the_gap_follows_a_change_from_outside_after_a_choice() {
        control("tilingGap").choose(2);
        fields.settings.userText = '{"tilingGap":"narrow"}';
        compare(control("tilingGap").currentIndex, 1);
    }

    function test_an_unknown_name_in_the_nix_configuration_is_told_too() {
        fields.facts = facts({ option: optionOn + "[Script-krohnkite]\nscreenDefaultLayout=:btree\n" });
        compare(said("unknownLayouts"), "„btree“ kennt das Kacheln nicht, es gilt „eins groß links“.");
    }

    function test_the_way_back_names_the_nix_configuration_where_the_values_are_from_there() {
        fields.facts = facts({ option: optionOn + ownLayouts });
        choose("tilingWide", "nicht kacheln");
        verify(said("wayBack").endsWith("was in deiner Nix-Konfiguration steht."), said("wayBack"));
    }

    function test_the_keyboard_alone_reaches_and_changes_every_field_in_their_order() {
        fields.facts = facts({ kwinrc: ownLayouts });
        control("tiling").forceActiveFocus();
        keyClick(Qt.Key_Space);
        compare(written().tiling, "off");
        for (const name of ["tilingWide", "tilingTall", "tilingGap"]) {
            keyClick(Qt.Key_Tab);
            verify(control(name).activeFocus, name);
        }
        keyClick(Qt.Key_Right);
        compare(written().tilingGap, "narrow");
        keyClick(Qt.Key_Tab);
        verify(control("ownValues").activeFocus);
        keyClick(Qt.Key_Space);
        compare(written(), { version: 1 });
    }
}
