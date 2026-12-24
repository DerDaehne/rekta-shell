import QtQuick
import QtTest
import Settings

TestCase {
    id: testCase

    name: "Settings"

    property var layers: null

    Component {
        id: layersComponent

        Layers {
            readonly property bool solid: value("background") !== "rekta"
        }
    }

    SignalSpy {
        id: writes

        target: testCase.layers
        signalName: "writeRequested"
    }

    function init() {
        layers = createTemporaryObject(layersComponent, this);
        writes.clear();
    }

    function written(): var {
        return JSON.parse(writes.signalArguments[writes.count - 1][0]);
    }

    function test_a_file_that_cannot_be_written_refuses_the_change_and_the_next_one_that_can_does_not() {
        const fail = () => layers.writeFailed = true;
        layers.writable = true;
        layers.writeRequested.connect(fail);
        verify(!layers.set("density", "compact"));
        verify(!layers.forget(["density"]));
        layers.writeRequested.disconnect(fail);
        verify(layers.set("density", "compact"));
        verify(layers.forget(["density"]));
    }

    function test_without_any_file_a_setting_has_the_shells_own_value() {
        compare(layers.value("background"), "solid");
        verify(!layers.differs("background"));
    }

    function test_a_nix_default_replaces_the_shells_own_value() {
        layers.defaultsText = '{"background":"rekta"}';
        compare(layers.value("background"), "rekta");
        compare(layers.preset("background"), "rekta");
        verify(!layers.differs("background"));
    }

    function test_the_users_value_wins_over_the_nix_default_and_differs_from_it() {
        layers.defaultsText = '{"background":"rekta"}';
        layers.userText = '{"version":1,"background":"solid"}';
        compare(layers.value("background"), "solid");
        compare(layers.preset("background"), "rekta");
        verify(layers.differs("background"));
    }

    function test_a_user_value_equal_to_the_default_does_not_differ() {
        layers.defaultsText = '{"background":"rekta"}';
        layers.userText = '{"version":1,"background":"rekta"}';
        verify(!layers.differs("background"));
    }

    function test_a_value_of_another_type_than_the_settings_own_is_not_taken() {
        layers.defaultsText = '{"background":"rekta"}';
        layers.userText = '{"version":1,"background":3}';
        compare(layers.value("background"), "rekta");
        layers.defaultsText = '{"background":true}';
        compare(layers.value("background"), "solid");
    }

    function test_a_saved_echo_choice_stays_the_users_over_the_solid_default() {
        layers.userText = '{"version":1,"background":"rekta"}';
        compare(layers.value("background"), "rekta");
        verify(layers.differs("background"));
        compare(layers.preset("background"), "solid");
    }

    function test_density_is_automatic_until_the_nix_default_or_the_user_sets_it() {
        compare(layers.value("density"), "auto");
        layers.defaultsText = '{"density":"comfortable"}';
        compare(layers.value("density"), "comfortable");
        layers.userText = '{"version":1,"density":"compact"}';
        compare(layers.value("density"), "compact");
    }

    function test_a_changed_user_file_takes_effect_at_once() {
        verify(layers.solid);
        layers.userText = '{"version":1,"background":"rekta"}';
        verify(!layers.solid);
        layers.userText = "";
        verify(layers.solid);
    }

    function test_a_broken_user_file_leaves_the_defaults_and_is_never_written_over() {
        layers.writable = true;
        layers.defaultsText = '{"background":"rekta"}';
        for (const broken of ['{"background":"rekta"', '["rekta"]', '"rekta"', '{"version":"1","background":"rekta"}']) {
            ignoreWarning(/settings.json holds no JSON object/);
            layers.userText = broken;
            compare(layers.fault, "broken", broken);
            compare(layers.value("background"), "rekta", broken);
            verify(!layers.set("background", "solid"), broken);
            layers.userText = "";
        }
        compare(writes.count, 0);
    }

    function test_a_file_of_a_later_version_is_read_but_never_written() {
        layers.writable = true;
        layers.userText = '{"version":2,"background":"solid"}';
        compare(layers.fault, "newer");
        compare(layers.value("background"), "solid");
        verify(!layers.set("background", "rekta"));
        compare(writes.count, 0);
    }

    function test_without_the_write_gate_nothing_is_written() {
        verify(!layers.writable, "the gate starts closed");
        verify(!layers.set("background", "solid"));
        compare(writes.count, 0);
    }

    function test_a_key_in_writable_keys_is_written_with_the_gate_closed_and_no_other_key_is() {
        layers.writableKeys = ["density"];
        verify(!layers.set("background", "solid"), "another key stays the apps");
        compare(writes.count, 0);
        verify(layers.set("density", "compact"));
        compare(written(), {
            version: 1,
            density: "compact"
        });
    }

    function test_a_new_user_file_starts_at_version_one() {
        layers.writable = true;
        verify(layers.set("background", "solid"));
        compare(written(), {
            version: 1,
            background: "solid"
        });
    }

    function test_the_keys_proto_constructor_and_prototype_of_a_settings_file_are_no_setting_and_a_write_keeps_them() {
        layers.writable = true;
        layers.userText = '{"version":1,"__proto__":{"background":"rekta"},"constructor":{"background":"rekta"},"prototype":{"background":"rekta"}}';
        compare(layers.value("background"), "solid");
        verify(layers.set("density", "compact"));
        const text = writes.signalArguments[writes.count - 1][0];
        const keys = Object.keys(JSON.parse(text));
        compare(keys.sort(), ["__proto__", "constructor", "density", "prototype", "version"]);
        compare(JSON.parse(text).__proto__, {
            background: "rekta"
        });
    }

    function test_a_write_keeps_every_key_it_does_not_know() {
        layers.writable = true;
        layers.userText = '{"version":1,"later":{"tiles":[1,2]},"background":"rekta"}';
        verify(layers.set("background", "solid"));
        compare(written(), {
            version: 1,
            later: {
                tiles: [1, 2]
            },
            background: "solid"
        });
    }

    function test_only_a_setting_there_is_in_its_own_type_is_written() {
        layers.writable = true;
        verify(!layers.set("unknown", "solid"));
        verify(!layers.set("background", 1));
        compare(writes.count, 0);
    }

    function test_escape_in_the_search_defaults_to_the_shells_current_behaviour() {
        compare(layers.value("searchEscape"), "close");
    }

    function test_a_nix_default_and_the_users_choice_for_escape_in_the_search_are_followed_live() {
        layers.defaultsText = '{"searchEscape":"back"}';
        compare(layers.value("searchEscape"), "back");
        layers.userText = '{"version":1,"searchEscape":"close"}';
        compare(layers.value("searchEscape"), "close");
        verify(layers.differs("searchEscape"));
        layers.userText = "";
        compare(layers.value("searchEscape"), "back");
    }

    function test_zuletzt_shows_unless_the_nix_default_or_the_user_turns_it_off() {
        compare(layers.value("showRecent"), true);
        layers.defaultsText = '{"showRecent":false}';
        compare(layers.value("showRecent"), false);
        layers.userText = '{"version":1,"showRecent":true}';
        compare(layers.value("showRecent"), true);
        layers.userText = '{"version":1,"showRecent":"no"}';
        compare(layers.value("showRecent"), false, "a value of the wrong type is ignored");
    }

    function test_the_shell_sounds_unless_the_nix_default_or_the_user_turns_it_off() {
        compare(layers.value("sounds"), true);
        layers.defaultsText = '{"sounds":false}';
        compare(layers.value("sounds"), false);
        layers.userText = '{"version":1,"sounds":true}';
        compare(layers.value("sounds"), true);
    }

    function test_other_programs_windows_stay_opaque_until_the_user_chooses_see_through_at_the_slight_step() {
        compare(layers.value("seeThrough"), "none");
        compare(layers.value("seeThroughStep"), "slight");
        layers.userText = '{"version":1,"seeThrough":"inactive","seeThroughStep":"strong"}';
        compare(layers.value("seeThrough"), "inactive");
        compare(layers.value("seeThroughStep"), "strong");
        layers.userText = '{"version":1,"seeThrough":true,"seeThroughStep":0.5}';
        compare(layers.value("seeThrough"), "none", "a value of the wrong type is ignored");
        compare(layers.value("seeThroughStep"), "slight", "a value of the wrong type is ignored");
    }

    function test_escape_in_the_search_of_the_wrong_type_is_ignored() {
        layers.userText = '{"version":1,"searchEscape":true}';
        compare(layers.value("searchEscape"), "close");
    }

    function test_the_gate_lets_the_app_write_the_new_keys_and_keeps_the_others() {
        layers.writable = true;
        layers.userText = '{"version":1,"density":"compact"}';
        verify(layers.set("searchEscape", "back"));
        compare(written().searchEscape, "back");
        compare(written().density, "compact");
        verify(!layers.set("searchEscape", 3));
    }

    function test_the_shell_with_the_gate_closed_cannot_write_the_new_keys() {
        verify(!layers.set("searchEscape", "back"));
        compare(writes.count, 0);
    }

    function test_there_is_no_start_tempo_to_set_and_an_old_one_in_the_file_is_ignored_and_kept_on_write() {
        failOnWarning(/./);
        verify(!layers.builtIn.hasOwnProperty("startTempo"));
        layers.writable = true;
        layers.defaultsText = '{"startTempo":"rekta"}';
        layers.userText = '{"version":1,"startTempo":"rekta"}';
        compare(layers.value("startTempo"), undefined);
        verify(!layers.set("startTempo", "fast"));
        verify(layers.set("searchEscape", "back"));
        compare(written().startTempo, "rekta");
    }

    function test_no_tile_of_the_side_panel_is_wide_until_the_user_lists_it() {
        compare(layers.value("panelWide"), []);
        layers.userText = '{"version":1,"panelWide":["sound","display"]}';
        compare(layers.value("panelWide"), ["sound", "display"]);
        verify(layers.differs("panelWide"));
    }

    function test_a_panel_wide_that_is_no_list_is_ignored() {
        for (const wrong of ['"sound"', '{"sound":true}', "null", "3", "true"]) {
            layers.userText = `{"version":1,"panelWide":${wrong}}`;
            compare(layers.value("panelWide"), [], wrong);
        }
    }

    function test_the_shell_may_write_the_panels_tile_sizes_through_a_closed_gate_and_keeps_the_other_keys() {
        layers.writableKeys = ["density", "panelWide"];
        layers.userText = '{"version":1,"background":"rekta","futureKey":[1]}';
        verify(layers.set("panelWide", ["session"]));
        compare(written().panelWide, ["session"]);
        compare(written().background, "rekta");
        compare(written().futureKey, [1]);
        verify(!layers.set("panelWide", "session"));
        verify(!layers.set("panelWide", {}));
        verify(!layers.set("background", "solid"));
    }

    function test_a_broken_file_is_not_written_and_every_tile_stays_small() {
        layers.writableKeys = ["panelWide"];
        layers.userText = "{broken";
        compare(layers.value("panelWide"), []);
        verify(!layers.set("panelWide", ["sound"]));
        compare(writes.count, 0);
    }
}
