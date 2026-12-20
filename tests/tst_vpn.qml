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

    function init() {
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
        tryVerify(() => !findChild(side, "comingIn").running, Tokens.durationModerate * 4, "it has come in");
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
