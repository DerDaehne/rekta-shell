pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import DBusCounterpart
import Rekta
import "../shell/services"

TestCase {
    id: testCase

    name: "ShellState"

    readonly property string service: "rekta.Actions"
    readonly property string path: "/rekta/Actions"
    readonly property string iface: "rekta.State1"
    readonly property string properties: "org.freedesktop.DBus.Properties"
    readonly property var everySurface: ["start", "controls", "notifications", "session", "key-map", "calendar", "background", "more"]

    // Every PropertiesChanged the counterpart heard in this file, and the interfaces that have owned the name: one of an
    // earlier test may still send as it goes, so only the current owner's count.
    property var heardAll: []
    property var owners: []
    property string owner
    readonly property var heard: heardAll.filter(signal => signal.sender === owner)
    property var shellState: null
    property int openCalls: 0

    // The sources, as the shell binds them.
    property bool dark: false
    property bool doNotDisturb: false
    property real doNotDisturbEnds: 0
    property int unseen: 0
    property var surfaces: []
    property bool toastHasKeyboard: false

    Toaster {
        id: toaster

        width: 400
    }

    Counterpart {
        id: counterpart

        onHeard: (sender, path, member, signature, values) => testCase.heardAll = [...testCase.heardAll, {
                sender,
                path,
                member,
                signature,
                values
            }]
    }

    Component {
        id: stateComponent

        ShellState {
            dark: testCase.dark
            doNotDisturb: testCase.doNotDisturb
            doNotDisturbEnds: testCase.doNotDisturbEnds
            unseen: testCase.unseen
            surfaces: testCase.surfaces
            toast: toaster.open
            toastHasKeyboard: testCase.toastHasKeyboard
        }
    }

    Component {
        id: exporterComponent

        ActionsInterface {
            sessionDesktop: ""
            entries: []
            shellState: testCase.shellState
        }
    }

    function initTestCase() {
        verify(counterpart.listen(properties, "PropertiesChanged"));
        // A round trip on the counterpart's connection: its subscription has reached the bus.
        counterpart.nameOwner("org.freedesktop.DBus");
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        toaster.dismiss();
        tryCompare(toaster, "open", null);
        dark = false;
        doNotDisturb = false;
        doNotDisturbEnds = 0;
        unseen = 0;
        surfaces = [];
        toastHasKeyboard = false;
        owner = "";
        shellState = createTemporaryObject(stateComponent, testCase);
    }

    function cleanup() {
        tryVerify(() => openCalls === 0, 30000, "every call of the test has been answered before the next test starts");
    }

    function exportFor(sessionDesktop: string): var {
        // An interface of an earlier test may still hold the name until its deferred destruction has run.
        tryVerify(() => counterpart.nameOwner(service) === "");
        const exporter = createTemporaryObject(exporterComponent, testCase, {
            sessionDesktop
        });
        if (sessionDesktop === "rekta") {
            tryVerify(() => counterpart.nameOwner(service) !== "");
            owner = counterpart.nameOwner(service);
            owners = [...owners, owner];
        }
        return exporter;
    }

    function callShell(iface: string, member: string, args: var): var {
        const holder = {
            answer: null
        };
        const callId = counterpart.call(service, path, iface, member, args);
        openCalls++;
        const take = (signature, values, error, repliedId) => {
            if (repliedId !== callId)
                return;
            holder.answer = {
                signature,
                values,
                error
            };
            counterpart.replied.disconnect(take);
            testCase.openCalls--;
        };
        counterpart.replied.connect(take);
        tryVerify(() => holder.answer !== null);
        return holder.answer;
    }

    function readAll(): var {
        const answer = callShell(properties, "GetAll", [iface]);
        compare(answer.error, "");
        compare(answer.signature, "a{sv}");
        return answer.values[0];
    }

    function read(name: string): var {
        const answer = callShell(properties, "Get", [iface, name]);
        compare(answer.error, "", name);
        compare(answer.signature, "v", name);
        return answer.values[0];
    }

    function introspect(): string {
        return callShell("org.freedesktop.DBus.Introspectable", "Introspect", []).values[0];
    }

    function stateXml(xml: string): string {
        const start = xml.indexOf(`<interface name="${iface}">`);
        verify(start >= 0, xml);
        return xml.slice(start, xml.indexOf("</interface>", start));
    }

    function surface(name: string, open: bool, keyboard: bool): var {
        return {
            name,
            open,
            keyboard
        };
    }

    // A change made now has been announced once the next PropertiesChanged of the current owner has arrived.
    function nextChange(count: int): var {
        tryVerify(() => heard.length === count + 1, 5000, `a PropertiesChanged after ${count}`);
        return heard[count];
    }

    function test_in_the_rekta_session_the_state_is_a_second_interface_of_the_actions_object() {
        exportFor("rekta");
        const xml = introspect();
        verify(xml.includes(`<interface name="rekta.Actions1">`), xml);
        const state = stateXml(xml);
        compare(state.match(/<property name="[^"]*" type="[^"]*"/g), [`<property name="Version" type="u"`, `<property name="Dark" type="b"`, `<property name="DoNotDisturb" type="b"`, `<property name="DoNotDisturbEnds" type="x"`, `<property name="Open" type="as"`, `<property name="Focus" type="s"`, `<property name="Toast" type="s"`, `<property name="UnseenNotifications" type="u"`]);
        compare(state.match(/<(method|signal) /g), null, "the state has no methods and no signals of its own");
        compare(state.match(/EmitsChangedSignal" value="[a-z]*"/g), [`EmitsChangedSignal" value="const"`, ...Array(7).fill(`EmitsChangedSignal" value="invalidates"`)], "each property says how it changes, as busctl reads only a property's own annotation");
        const actionsVersion = callShell(properties, "Get", ["rekta.Actions1", "Version"]);
        compare(actionsVersion.values, [1], "a property of the actions is still the actions' own");
        compare(callShell("rekta.Actions1", "ListActions", []).values, [[]]);
    }

    function test_reading_all_gives_each_property_typed_as_declared_an_empty_list_of_open_surfaces_too() {
        exportFor("rekta");
        compare(readAll(), {
            Version: 1,
            Dark: false,
            DoNotDisturb: false,
            DoNotDisturbEnds: 0,
            Open: [],
            Focus: "",
            Toast: "",
            UnseenNotifications: 0
        });
        compare(counterpart.replyVariantTypes, {
            Version: "uint",
            Dark: "bool",
            DoNotDisturb: "bool",
            DoNotDisturbEnds: "qlonglong",
            Open: "QStringList",
            Focus: "QString",
            Toast: "QString",
            UnseenNotifications: "uint"
        });
    }

    function test_dark_and_do_not_disturb_with_its_end_follow_their_sources() {
        exportFor("rekta");
        dark = true;
        compare(read("Dark"), true);
        doNotDisturb = true;
        compare(read("DoNotDisturb"), true);
        compare(read("DoNotDisturbEnds"), 0, "switched on until it is switched off: no end");
        doNotDisturbEnds = 1764432000000;
        compare(read("DoNotDisturbEnds"), 1764432000000);
        doNotDisturb = false;
        compare(read("DoNotDisturb"), false);
        compare(read("DoNotDisturbEnds"), 0, "an end that has passed is no end");
    }

    function test_open_names_each_surface_that_shows_once_in_a_fixed_order_and_nothing_else() {
        exportFor("rekta");
        for (const name of everySurface) {
            surfaces = [surface(name, true, false)];
            compare(read("Open"), [name], name);
        }
        // Two bars, each with its floating surfaces.
        surfaces = [surface("more", true, false), surface("calendar", false, false), surface("start", true, false), surface("calendar", true, false), surface("background", false, false), surface("session", false, false)];
        compare(read("Open"), ["start", "calendar", "more"]);
        surfaces = [surface("start", false, true), surface("a window's title", true, false)];
        compare(read("Open"), []);
    }

    function test_focus_names_the_surface_that_holds_the_keyboard_the_toast_before_any() {
        exportFor("rekta");
        for (const name of everySurface) {
            surfaces = [surface(name, true, true)];
            compare(read("Focus"), name, name);
        }
        surfaces = [surface("start", true, false), surface("controls", true, false)];
        compare(read("Focus"), "", "the keyboard is with a window of another program");
        surfaces = [surface("session", false, true)];
        compare(read("Focus"), "session", "the keyboard counts whether or not its surface is told open");
        surfaces = [surface("more", true, true), surface("start", true, true), surface("an app", true, true)];
        compare(read("Focus"), "start", "between two the first in the list, and never a name from elsewhere");
        toastHasKeyboard = true;
        compare(read("Focus"), "toast");
    }

    function test_toast_tells_only_whether_the_standing_toast_is_a_notification() {
        exportFor("rekta");
        compare(read("Toast"), "");
        toaster.show("Backup finished", {
            notification: true,
            sender: "Backups"
        });
        compare(read("Toast"), "notification");
        toaster.show("angeheftet", {
            undo: () => {}
        });
        compare(read("Toast"), "shell");
        toaster.show("Backup finished", {
            notification: true
        });
        compare(read("Toast"), "notification", "a notification without sender or title");
        toaster.show("neu anmelden", {
            title: "rekta",
            sender: "rekta"
        });
        compare(read("Toast"), "shell", "a toast of the shell with a title and a sender");
        toaster.dismiss();
        compare(read("Toast"), "");
    }

    function test_unseen_notifications_is_the_count_meldungen_shows() {
        exportFor("rekta");
        unseen = 3;
        compare(read("UnseenNotifications"), 3);
    }

    function test_each_real_change_sends_one_properties_changed_naming_exactly_what_changed() {
        exportFor("rekta");
        dark = true;
        compare(nextChange(0), {
            sender: owner,
            path: path,
            member: "PropertiesChanged",
            signature: "sa{sv}as",
            values: [iface, {}, ["Dark"]]
        });
        doNotDisturb = true;
        unseen = 2;
        compare(nextChange(1).values, [iface, {}, ["DoNotDisturb", "UnseenNotifications"]], "two changes in one turn, one signal");
        surfaces = [surface("start", true, true)];
        compare(nextChange(2).values, [iface, {}, ["Open", "Focus"]]);
        toaster.show("Backup finished", {
            notification: true
        });
        compare(nextChange(3).values, [iface, {}, ["Toast"]]);
        doNotDisturbEnds = 1764432000000;
        compare(nextChange(4).values, [iface, {}, ["DoNotDisturbEnds"]]);
    }

    function test_a_value_that_stays_or_comes_back_within_a_turn_sends_nothing() {
        exportFor("rekta");
        doNotDisturb = true;
        doNotDisturbEnds = 1764432000000;
        surfaces = [surface("start", true, true)];
        compare(nextChange(0).values, [iface, {}, ["DoNotDisturb", "DoNotDisturbEnds", "Open", "Focus"]]);
        // The same surfaces anew, the end read again as a clock ticks, a look switched and back, a window's name.
        surfaces = [surface("start", true, true), surface("a window's title", true, true)];
        doNotDisturbEnds = 1764432000000.4;
        dark = true;
        dark = false;
        doNotDisturb = false;
        doNotDisturb = true;
        unseen = 1;
        // Only the count has changed, and its signal is the next one.
        compare(nextChange(1).values, [iface, {}, ["UnseenNotifications"]]);
        counterpart.nameOwner("org.freedesktop.DBus");
        compare(heard.length, 2);
    }

    function test_outside_the_rekta_session_nothing_is_owned_and_no_change_is_sent() {
        for (const sessionDesktop of ["", "KDE", "plasmawayland"]) {
            const exporter = exportFor(sessionDesktop);
            compare(counterpart.nameOwner(service), "", sessionDesktop);
            dark = !dark;
            unseen++;
            exporter.destroy();
        }
        // The signal of an owner after them: anything they had sent would have come before it.
        exportFor("rekta");
        unseen = 100;
        nextChange(0);
        counterpart.nameOwner("org.freedesktop.DBus");
        compare(heardAll.filter(signal => !owners.includes(signal.sender)), []);
    }

    function test_no_word_of_a_notification_and_no_name_from_elsewhere_reaches_the_bus() {
        exportFor("rekta");
        const secrets = ["x-ray", "Arzttermin", "Kranich", "Klinikportal", "Inbox"];
        toaster.show("Bring the x-ray to room 4", {
            notification: true,
            title: "Arzttermin bei Dr. Kranich",
            sender: "Klinikportal",
            stays: true,
            act: {
                label: "Kranich anrufen",
                run: () => {}
            }
        });
        unseen = 1;
        surfaces = [surface("Inbox – Kranich", true, true), surface("notifications", true, false)];
        const change = nextChange(0);
        const all = readAll();
        const said = JSON.stringify([all, change, introspect(), heard]);
        for (const secret of secrets)
            verify(!said.toLowerCase().includes(secret.toLowerCase()), `${secret} in ${said}`);
        compare(all.Toast, "notification");
        compare(all.Open, ["notifications"]);
        compare(all.Focus, "");
        const words = [...everySurface, "toast", "notification", "shell", ""];
        for (const value of [all.Focus, all.Toast, ...all.Open])
            verify(words.includes(value), value);
    }
}
