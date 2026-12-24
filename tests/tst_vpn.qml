pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import QtTest
import DBusCounterpart
import Panel
import Rekta
import RektaShell.DBus

// The VPN connections NetworkManager has active, as rows after "kabel" in the level of netz, read from its stand-in on the
// private bus while that level stands.
TestCase {
    id: testCase

    name: "Vpn"
    visible: true
    when: windowShown
    width: 1000
    height: 720

    // NMActiveConnectionState.
    readonly property int activating: 1
    readonly property int activated: 2
    readonly property int deactivating: 3
    property var scene
    property var side
    property var controls

    component FakeWiredDevice: QtObject {
        property bool connected: true
    }

    component Host: Item {
        id: host

        property alias controls: controlsFacet
        property alias panel: panel

        width: 900
        height: 640

        SidePanel {
            id: panel

            anchors.fill: parent
            titles: ["steuerung", "meldungen"]

            Controls {
                id: controlsFacet

                objectName: "controls"
                networkManagerBus: DBusConnection.Session
                wiredDevice: FakeWiredDevice {}
                sheets: panel.sheets
                levels: panel.levels
                floats: panel.floatLayer
            }

            Item {
                objectName: "messages"
            }
        }
    }

    Component {
        id: hostComponent

        Host {}
    }

    Component {
        id: managerComponent

        FakeNetworkManager {}
    }

    Component {
        id: otherComponent

        FakeScreenBrightness {}
    }

    function init() {
        KeyboardHand.leads = true;
        KeyboardHand.keyed = false;
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "off";
        scene = createTemporaryObject(hostComponent, testCase);
        side = scene.panel;
        controls = scene.controls;
    }

    function cleanup() {
        Prefs.motion = "system";
    }

    function manager(): var {
        return createTemporaryObject(managerComponent, testCase);
    }

    function showSettled() {
        side.show(0);
        tryVerify(() => !findChild(side, "passage").arriving, Tokens.durationModerate * 4, "it has come in");
    }

    function openLevel(): var {
        showSettled();
        const level = findChild(controls, "network");
        side.reveal(level);
        verify(level.open);
        return level;
    }

    function rows(): var {
        return findChild(controls, "vpnRows");
    }

    function row(index: int): var {
        return rows().itemAt(index);
    }

    function wordOf(item: var): string {
        return findChild(item, "words").text;
    }

    function rowOf(item: var): var {
        let row = item;
        while (row && !(row instanceof PanelRow))
            row = row.parent;
        return row;
    }

    function stateOf(item: var): string {
        return findChild(item, "vpnState").word;
    }

    function test_without_networkmanager_on_the_bus_the_level_shows_no_vpn_row_and_logs_nothing() {
        failOnWarning(/./);
        controls.networkManagerBus = DBusConnection.System;
        openLevel();
        verify(findChild(controls, "wiredState").visible, "the level stands");
        compare(rows().count, 0, "on a bus that is not there");
        side.show(1);
        controls.networkManagerBus = DBusConnection.Session;
        openLevel();
        compare(rows().count, 0, "on a bus without the manager");
        const stand = manager();
        stand.addConnection("Office", "vpn", true, activated);
        tryCompare(rows(), "count", 1, 1000, "the manager arriving is read, so the reads before it were answered");
    }

    function test_an_active_vpn_connection_is_one_row_after_the_cable_with_its_name_and_the_word_verbunden() {
        const stand = manager();
        stand.addConnection("Office", "vpn", true, activated);
        const level = openLevel();
        tryCompare(rows(), "count", 1);
        const vpn = row(0);
        compare(wordOf(vpn), "vpn · Office");
        compare(stateOf(vpn), "verbunden");
        compare(findChild(vpn, "vpnState").status, "info");
        const cable = rowOf(findChild(controls, "wiredState"));
        waitForItemPolished(vpn.parent);
        compare(vpn.mapToItem(level, 0, 0).y, cable.mapToItem(level, 0, cable.height).y + Tokens.spaceM, "right below the cable");
    }

    function test_a_wireguard_connection_is_a_vpn_without_saying_so() {
        const stand = manager();
        stand.addConnection("Tunnel", "wireguard", false, activated);
        openLevel();
        tryCompare(rows(), "count", 1);
        compare(wordOf(row(0)), "vpn · Tunnel");
    }

    function test_a_vpn_being_set_up_says_wartet_and_its_row_goes_when_it_is_deactivated() {
        const stand = manager();
        const path = stand.addConnection("Office", "vpn", true, activating);
        openLevel();
        tryCompare(rows(), "count", 1);
        compare(stateOf(row(0)), "wartet");
        compare(findChild(row(0), "vpnState").status, "warning");
        stand.setState(path, activated);
        tryVerify(() => stateOf(row(0)) === "verbunden");
        stand.setState(path, deactivating);
        tryCompare(rows(), "count", 0);
        stand.setState(path, activating);
        tryCompare(rows(), "count", 1);
        stand.removeConnection(path);
        tryCompare(rows(), "count", 0);
    }

    function test_a_vpn_that_comes_while_the_level_stands_shows_up_at_once() {
        const stand = manager();
        openLevel();
        stand.addConnection("Late", "vpn", true, activated);
        tryCompare(rows(), "count", 1);
        compare(wordOf(row(0)), "vpn · Late");
    }

    function test_two_vpn_connections_are_two_rows_in_the_order_of_networkmanager_and_a_plain_connection_is_none() {
        const stand = manager();
        stand.addConnection("Home Wi-Fi", "802-11-wireless", false, activated);
        stand.addConnection("Second", "vpn", true, activated);
        stand.addConnection("Cable", "802-3-ethernet", false, activated);
        stand.addConnection("First", "wireguard", false, activating);
        openLevel();
        tryCompare(rows(), "count", 2);
        compare(wordOf(row(0)), "vpn · Second");
        compare(wordOf(row(1)), "vpn · First");
        compare(stateOf(row(1)), "wartet");
    }

    function test_the_connections_are_watched_only_while_the_level_of_netz_is_open() {
        const stand = manager();
        const path = stand.addConnection("Office", "vpn", true, activated);
        stand.watchMatches();
        showSettled();
        stand.setState(path, activating);
        wait(100);
        compare(stand.readsAt(""), 0, "nothing is read while the level is closed");
        compare(stand.connectionMatches(), 0, "no connection is subscribed to");
        const level = openLevel();
        tryCompare(rows(), "count", 1);
        tryVerify(() => stand.connectionMatches() === 1, 1000, "the connection is watched while the level stands");
        stand.forgetCalls();
        stand.setState(path, activated);
        tryVerify(() => stand.readsAt("") > 0, 1000, "and its change is read");
        level.close();
        tryVerify(() => stand.connectionMatches() === 0, 1000, "the subscription goes with the level");
        tryCompare(rows(), "count", 0);
        stand.forgetCalls();
        stand.setState(path, activating);
        wait(100);
        compare(stand.readsAt(""), 0, "a change after closing is not read");
    }

    function test_a_change_of_something_else_on_a_connection_reads_nothing() {
        const stand = manager();
        const path = stand.addConnection("Office", "vpn", true, activated);
        openLevel();
        tryCompare(rows(), "count", 1);
        stand.forgetCalls();
        stand.changeOther(path);
        stand.setState(path, activating);
        tryVerify(() => stateOf(row(0)) === "wartet");
        compare(stand.readsAt(""), 2, "the change of State read the list and the connection once, the other change nothing");
    }

    function test_a_manager_that_lists_more_connections_than_the_limit_is_read_up_to_it() {
        const stand = manager();
        for (let number = 1; number <= 40; ++number)
            stand.addConnection(`Tunnel ${number}`, "wireguard", false, activated);
        openLevel();
        tryCompare(rows(), "count", 32);
        compare(wordOf(row(31)), "vpn · Tunnel 32");
    }

    function test_the_rows_go_when_networkmanager_leaves_the_bus_and_its_new_list_shows_when_it_returns() {
        const stand = manager();
        const path = stand.addConnection("Office", "vpn", true, activated);
        stand.watchMatches();
        openLevel();
        tryCompare(rows(), "count", 1);
        const asked = stand.callsToManager();
        stand.running = false;
        tryCompare(rows(), "count", 0, 1000, "no row stands for a manager that is gone");
        compare(stand.callsToManager(), asked, "a manager that has left is not asked, as the call would start it again");
        stand.removeConnection(path);
        stand.addConnection("Home", "wireguard", false, activated);
        stand.running = true;
        tryCompare(rows(), "count", 1, 1000, "the manager that returns is read at once");
        compare(wordOf(row(0)), "vpn · Home");
    }

    function test_a_change_of_something_else_on_the_manager_reads_nothing() {
        const stand = manager();
        stand.addConnection("Office", "vpn", true, activated);
        openLevel();
        tryCompare(rows(), "count", 1);
        stand.forgetCalls();
        stand.changeOther("/org/freedesktop/NetworkManager");
        stand.addConnection("Second", "vpn", true, activated);
        tryCompare(rows(), "count", 2);
        compare(stand.readsAt(""), 3, "the new list and its two connections were read once, the other change read nothing");
    }

    // A connection with a wrong type in one property, beside a good one that shows it was read.
    function showsOnlyTheGoodOneBeside(properties: var) {
        const stand = manager();
        stand.addRawConnection(properties);
        stand.addConnection("Good", "wireguard", false, activated);
        openLevel();
        tryCompare(rows(), "count", 1);
        compare(wordOf(row(0)), "vpn · Good");
    }

    function test_a_connection_whose_name_is_not_text_is_no_row() {
        showsOnlyTheGoodOneBeside({ Id: 42, Type: "wireguard", Vpn: false, State: activated });
    }

    function test_a_connection_that_says_vpn_with_a_string_is_no_row() {
        showsOnlyTheGoodOneBeside({ Id: "Liar", Type: "802-3-ethernet", Vpn: "true", State: activated });
    }

    function test_a_connection_whose_state_is_text_is_no_row() {
        showsOnlyTheGoodOneBeside({ Id: "Texty", Type: "wireguard", Vpn: false, State: "2" });
    }

    function test_a_change_that_is_not_a_dictionary_is_ignored_and_the_rows_stay() {
        const stand = manager();
        const path = stand.addConnection("Office", "vpn", true, activated);
        openLevel();
        tryCompare(rows(), "count", 1);
        const active = "org.freedesktop.NetworkManager.Connection.Active";
        stand.announceRaw("/org/freedesktop/NetworkManager", [active, "oops", []]);
        stand.announceRaw(path, [active, "oops", []]);
        stand.setState(path, activating);
        tryVerify(() => stateOf(row(0)) === "wartet", 1000, "the signals after the wrong ones were handled");
        compare(rows().count, 1);
    }

    function test_a_name_is_cut_to_256_characters_and_one_of_exactly_that_many_stays_whole() {
        const stand = manager();
        stand.addConnection("a".repeat(256), "wireguard", false, activated);
        stand.addConnection("b".repeat(257), "wireguard", false, activated);
        openLevel();
        tryCompare(rows(), "count", 2);
        compare(wordOf(row(0)), `vpn · ${"a".repeat(256)}`);
        compare(wordOf(row(1)), `vpn · ${"b".repeat(256)}`);
    }

    function test_a_read_that_fails_takes_the_rows_away() {
        const stand = manager();
        const path = stand.addConnection("Office", "vpn", true, activated);
        openLevel();
        tryCompare(rows(), "count", 1);
        stand.failReads(true);
        stand.setState(path, activating);
        tryCompare(rows(), "count", 0, 1000, "a list that cannot be read shows no row");
    }

    function test_another_name_coming_and_going_on_the_bus_reads_nothing() {
        const stand = manager();
        const path = stand.addConnection("Office", "vpn", true, activated);
        openLevel();
        tryCompare(rows(), "count", 1);
        const other = createTemporaryObject(otherComponent, testCase);
        stand.forgetCalls();
        other.running = false;
        other.running = true;
        stand.setState(path, activating);
        tryVerify(() => stateOf(row(0)) === "wartet");
        compare(stand.readsAt(""), 2, "only the change of State was read");
    }

    function test_the_rows_of_the_panel_keep_their_accessibility_and_the_vpn_state_is_not_spoken_twice() {
        const stand = manager();
        stand.addConnection("Office", "vpn", true, activated);
        openLevel();
        tryCompare(rows(), "count", 1);
        const cable = rowOf(findChild(controls, "wiredState"));
        compare(AccessibleNodes.under(cable).map(node => [node.role, node.name]), [[Accessible.StaticText, "kabel, verbunden"]]);
        verify(!stand.hasAccessibleAttached(findChild(cable, "words")), "nor are its words");
        verify(!stand.hasAccessibleAttached(findChild(row(0), "words")), "the words of the vpn row are in its name only");
        compare(AccessibleNodes.under(row(0)).map(node => [node.role, node.name]), [[Accessible.StaticText, "vpn, Office, verbunden"]], "its state is in its name alone");
    }

    function test_a_list_holding_what_is_no_object_path_reads_only_the_paths_and_logs_nothing() {
        failOnWarning(/./);
        const stand = manager();
        const path = stand.addConnection("Good", "wireguard", false, activated);
        stand.answerActiveConnectionsWith([5, "not a path", path, { a: 1 }]);
        openLevel();
        tryCompare(rows(), "count", 1);
        compare(wordOf(row(0)), "vpn · Good");
    }

    function test_the_row_is_read_as_vpn_its_name_then_its_state_and_the_word_under_the_tile_netz_does_not_change() {
        const stand = manager();
        const path = stand.addConnection("Office", "vpn", true, activating);
        showSettled();
        const tile = findChild(controls, "networkTile");
        const word = findChild(tile, "state").text;
        openLevel();
        tryCompare(rows(), "count", 1);
        compare(row(0).Accessible.name, "vpn, Office, wartet");
        stand.setState(path, activated);
        tryVerify(() => row(0).Accessible.name === "vpn, Office, verbunden");
        compare(findChild(tile, "state").text, word, "the tile says what it said");
    }

    function test_a_name_that_looks_like_markup_or_an_object_member_is_plain_text() {
        const stand = manager();
        stand.addConnection("<b>__proto__</b>", "vpn", true, activated);
        openLevel();
        tryCompare(rows(), "count", 1);
        compare(wordOf(row(0)), "vpn · <b>__proto__</b>");
        compare(findChild(row(0), "words").textFormat, Text.PlainText);
    }
}
