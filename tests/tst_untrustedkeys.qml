pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Notices
import Panel
import Rekta
import Readout
import SettingsApp
import Start
import "../shell/services"

// What other programs, networks and files name themselves is never a key of an object of the shell's own: "__proto__",
// "toString" and "constructor" are names like any other.
TestCase {
    id: testCase

    name: "UntrustedKeys"
    visible: true
    when: windowShown
    width: 800
    height: 600

    readonly property var names: ["__proto__", "toString", "constructor"]
    property var apps: []

    function namesData() {
        return names.map(name => ({ tag: name, name: name }));
    }

    function init() {
        apps = [];
        failOnWarning(/TypeError|ReferenceError|Binding loop|Unable to assign/);
    }

    FakeNotifications {
        id: fakes
    }

    Component {
        id: boardComponent

        NoticeBoard {
            toaster: Toaster {}
            quiet: true
        }
    }

    Component {
        id: controlsComponent

        Controls {
            width: 400
        }
    }

    Component {
        id: providersComponent

        ActionProviders {
            sessionDesktop: "rekta"
            apps: testCase.apps
        }
    }

    Component {
        id: startComponent

        StartPlace {
            width: testCase.width
            height: testCase.height
        }
    }

    Component {
        id: pinnedComponent

        PinnedApps {}
    }

    Component {
        id: fileComponent

        FakeStartFile {}
    }

    function test_a_notification_of_an_app_named_like_an_object_member_is_counted_as_that_app_s_alone_data() {
        return namesData();
    }

    function test_a_notification_of_an_app_named_like_an_object_member_is_counted_as_that_app_s_alone(data) {
        const board = createTemporaryObject(boardComponent, testCase);
        compare(board.unseenByApp[data.name], undefined, "no app, no count");
        board.arrive(fakes.make({ appName: data.name, desktopEntry: "" }));
        board.arrive(fakes.make({ appName: "chat", desktopEntry: "org.example.chat" }));
        compare(board.unseenByApp[data.name], 1);
        compare(board.unseenByApp["org.example.chat"], 1);
        compare(Object.keys(board.unseenByApp).sort(), [data.name, "org.example.chat"].sort());
    }

    function test_a_wifi_that_failed_to_join_has_its_reason_under_its_own_name_even_when_it_is_named_like_an_object_member_data() {
        return namesData();
    }

    function test_a_wifi_that_failed_to_join_has_its_reason_under_its_own_name_even_when_it_is_named_like_an_object_member(data) {
        const controls = createTemporaryObject(controlsComponent, testCase);
        for (const name of testCase.names)
            compare(controls.failures[name] ?? "", "", `no reason for ${name} before a failure`);
        controls.failed({ name: data.name }, Controls.WifiAuthTimeout);
        compare(controls.failures[data.name], "zeitüberschreitung");
        compare(Object.keys(controls.failures), [data.name]);
        for (const other of testCase.names.filter(name => name !== data.name))
            compare(controls.failures[other] ?? "", "", `${other} stays without one`);
        controls.forgetFailure({ name: data.name });
        compare(Object.keys(controls.failures), []);
        compare(controls.failures[data.name] ?? "", "");
        controls.failed({ name: data.name }, Controls.WifiAuthTimeout);
        controls.forgetFailures();
        compare(Object.keys(controls.failures), []);
        for (const name of testCase.names)
            compare(controls.failures[name] ?? "", "", `none for ${name} after a new listing`);
    }

    function test_the_start_usage_file_has_no_count_for_an_app_named_like_an_object_member_until_it_is_started_data() {
        return namesData();
    }

    function test_the_start_usage_file_has_no_count_for_an_app_named_like_an_object_member_until_it_is_started(data) {
        for (const text of ["", "[]", "{}", `{"org.example.chat": 2}`])
            compare(Rules.parseStarts(text)[data.name] ?? 0, 0, JSON.stringify(text));
        const counted = Rules.counted(Rules.parseStarts("{}"), data.name);
        compare(counted[data.name] ?? 0, 1);
        for (const other of testCase.names.filter(name => name !== data.name))
            compare(counted[other] ?? 0, 0, `${other} is no start of ${data.name}`);
    }

    function test_the_desktop_files_read_have_no_entry_for_an_id_named_like_an_object_member_but_the_ones_they_do_name_data() {
        return namesData();
    }

    function test_the_desktop_files_read_have_no_entry_for_an_id_named_like_an_object_member_but_the_ones_they_do_name(data) {
        const dirs = ["/usr/share/applications"];
        const files = Rules.desktopFileKeys("/usr/share/applications/org.example.chat.desktop\0OnlyShowIn=GNOME;", dirs);
        compare(files[data.name], undefined);
        const named = Rules.desktopFileKeys([`/usr/share/applications/${data.name}.desktop\0Type=Application`, `/usr/share/applications/${data.name}.desktop\0OnlyShowIn=GNOME;`, ""].join("\n"), dirs);
        compare(named[data.name].OnlyShowIn, ["GNOME"]);
        compare(Object.keys(named), [data.name]);
    }

    function test_the_line_a_player_plays_is_kept_for_its_app_and_for_none_named_like_an_object_member_data() {
        return namesData();
    }

    function test_the_line_a_player_plays_is_kept_for_its_app_and_for_none_named_like_an_object_member(data) {
        const player = { trackTitle: "Teardrop", trackArtist: "" };
        compare(Rules.playingLines(player, data.name)[data.name], "Läuft gerade: Teardrop");
        compare(Rules.playingLines(null, data.name)[data.name], undefined, "nothing plays");
    }

    function test_the_start_counts_nothing_for_an_app_named_like_an_object_member_before_it_is_told_any_data() {
        return namesData();
    }

    function test_the_start_counts_nothing_for_an_app_named_like_an_object_member_before_it_is_told_any(data) {
        const start = createTemporaryObject(startComponent, testCase);
        compare(start.unseen[data.name] ?? 0, 0);
        compare(start.lines[data.name] ?? "", "");
        compare(start.starts[data.name] ?? 0, 0);
    }

    function test_the_pinned_list_keeps_one_row_key_per_entry_also_for_an_app_named_like_an_object_member_data() {
        return namesData();
    }

    function test_the_pinned_list_keeps_one_row_key_per_entry_also_for_an_app_named_like_an_object_member(data) {
        const file = createTemporaryObject(fileComponent, testCase, { text: JSON.stringify({ pinned: [{ id: data.name }, { id: data.name }] }) });
        const pinned = createTemporaryObject(pinnedComponent, testCase, { file: file });
        compare(pinned.wanted().map(row => row.key), [`${data.name}#1`, `${data.name}#2`]);
    }

    function test_an_app_named_like_an_object_member_that_implements_the_actions_is_looked_up_and_lists_none_data() {
        return namesData();
    }

    function test_an_app_named_like_an_object_member_that_implements_the_actions_is_looked_up_and_lists_none(data) {
        const providers = createTemporaryObject(providersComponent, testCase);
        compare(providers.list, [], "nobody has looked anything up yet");
        compare(providers.owners[data.name], undefined);
        compare(providers.rows[data.name], undefined);
        const app = { id: data.name, name: data.name, implements: ["rekta.Actions1"], actions: [] };
        testCase.apps = [app];
        providers.apps = testCase.apps;
        tryCompare(providers.owners, data.name, "");
        compare(Object.keys(providers.owners), [data.name]);
        compare(providers.list, []);
    }

    Component {
        id: readoutComponent

        KeyReadout {}
    }

    Component {
        id: exporterComponent

        ActionsInterface {
            sessionDesktop: ""
            entries: []
        }
    }

    SignalSpy {
        id: pressed

        signalName: "pressed"
    }

    function test_a_kmix_shortcut_named_like_an_object_member_is_no_volume_key_data() {
        return namesData();
    }

    function test_a_kmix_shortcut_named_like_an_object_member_is_no_volume_key(data) {
        const readout = createTemporaryObject(readoutComponent, testCase);
        pressed.target = readout;
        pressed.clear();
        readout.shortcutPressed("kmix", data.name);
        compare(pressed.count, 0);
        readout.shortcutPressed("kmix", "mute");
        compare(pressed.count, 1, "a volume key still shows");
    }

    function test_a_parameter_type_named_like_an_object_member_is_not_checked_data() {
        return namesData();
    }

    function test_a_parameter_type_named_like_an_object_member_is_not_checked(data) {
        const actions = createTemporaryObject(exporterComponent, testCase);
        compare(actions.fits(data.name, 1), true);
        compare(actions.fits("integer", "1"), false, "a listed type is still checked");
    }
}
