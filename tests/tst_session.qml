pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import Session
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "Session"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
    readonly property easingCurve landing: ({ type: Easing.Bezier, bezierCurve: Tokens.easeLanding })
    width: 1000
    height: 640

    readonly property string seat: "/org/freedesktop/DisplayManager/Seat0"
    // What the actions asked the launcher for, oldest first: ["run", command], ["launch", id], ["open", url] or
    // ["call", bus, service, path, interface, method, args, signature].
    property var asked: []
    // The replies to a lock and to the question whether the session is locked, which the launcher holds back until the
    // test gives them: reply(error, values).
    // The wall clock the countdown runs against, in ms.
    property double time: 1000000
    property var lockReply: null
    property var activeReply: null
    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var scene
    property var sessionBanner

    // Records what it is asked for instead of acting; a lock and the question whether it holds wait for their replies.
    component Recorder: QtObject {
        function run(command) {
            testCase.asked = [...testCase.asked, ["run", command]];
        }

        function lock() {
            run(["loginctl", "lock-session"]);
        }

        function launch(entry) {
            testCase.asked = [...testCase.asked, ["launch", entry.id]];
        }

        function open(url) {
            testCase.asked = [...testCase.asked, ["open", url]];
        }

        function call(onSystemBus, service, path, iface, method, args, signature, done) {
            testCase.asked = [...testCase.asked, ["call", onSystemBus ? "system" : "session", service, path, iface, method, args, signature]];
            if (method === "Lock")
                testCase.lockReply = done;
            else if (method === "GetActive")
                testCase.activeReply = done;
            else
                done?.(null, []);
        }
    }

    Component {
        id: sceneComponent

        // The banner over a place with the control that opened it.
        Item {
            property alias seatPath: sessionActions.seatPath
            property alias systemMonitor: sessionActions.systemMonitor
            property alias reportFile: sessionActions.reportFile

            width: 900
            height: 600

            Rectangle {
                anchors.fill: parent
                color: Tokens.color.bg

                Title {
                    x: Tokens.spaceL
                    y: 2 * Tokens.spaceXl
                    text: "nightly builds"
                }

                Button {
                    objectName: "opener"
                    x: Tokens.spaceL
                    y: 300
                    text: "steuerung"
                }
            }

            Recorder {
                id: recorder
            }

            Toaster {
                id: toastRegion

                objectName: "toaster"
                width: parent.width
            }

            SessionActions {
                id: sessionActions

                objectName: "sessionActions"

                launcher: recorder
                toaster: toastRegion
                seatPath: testCase.seat
                systemMonitor: ({
                        id: "org.kde.plasma-systemmonitor"
                    })
            }

            SessionBanner {
                objectName: "sessionBanner"
                anchors.fill: parent
                actions: sessionActions.actions
                clock: () => testCase.time
            }
        }
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    function init() {
        KeyboardHand.leads = true;
        KeyboardHand.keyed = false;
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "off";
        asked = [];
        time = 1000000;
        lockReply = null;
        activeReply = null;
        scene = createTemporaryObject(sceneComponent, testCase);
        sessionBanner = findChild(scene, "sessionBanner");
        named("opener").forceActiveFocus();
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.density = "auto";
    }

    function named(name: string): var {
        return findChild(scene, name);
    }

    function button(name: string): var {
        return findChild(sessionBanner, name);
    }

    function part(name: string): var {
        return findChild(sessionBanner, name);
    }

    readonly property var endingNames: ["logout", "reboot", "shutdown"]
    readonly property var actionNames: ["lock", "switchUser", "logout", "reboot", "shutdown", "systemMonitor"]

    // The call each action makes, as the recorder writes it down: none of them takes an argument.
    function callOf(service, path, iface, method, bus) {
        return ["call", bus ?? "session", service, path, iface, method, [], ""];
    }

    readonly property var lockCall: callOf("org.freedesktop.ScreenSaver", "/ScreenSaver", "org.freedesktop.ScreenSaver", "Lock")
    readonly property var activeCall: callOf("org.freedesktop.ScreenSaver", "/ScreenSaver", "org.freedesktop.ScreenSaver", "GetActive")
    readonly property var greeterCall: callOf("org.freedesktop.DisplayManager", seat, "org.freedesktop.DisplayManager.Seat", "SwitchToGreeter", "system")

    function test_it_shows_the_word_sitzung_and_the_six_actions_with_sperren_primary_the_others_quiet_and_holding_the_focus() {
        sessionBanner.show("");
        compare(part("word").text, "sitzung");
        compare(actionNames.map(name => button(name).text), ["sperren", "benutzer wechseln", "abmelden", "neu starten", "ausschalten", "systemmonitor"]);
        compare(actionNames.map(name => button(name).variant), ["primary", "quiet", "quiet", "quiet", "quiet", "quiet"]);
        verify(button("lock").activeFocus);
        compare(part("banner").Accessible.role, Accessible.Dialog);
        compare(part("banner").Accessible.name, "sitzung");
    }

    function test_it_spans_the_top_on_surface_in_a_banners_geometry_with_no_line_below() {
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        const banner = part("banner");
        const word = part("word");
        const actions = part("actions");
        compare(banner.x, 0);
        compare(banner.y, 0);
        compare(banner.width, 900, "full bleed");
        compare(banner.color, Tokens.color.surface);
        compare(word.x, Tokens.spaceXl, "space-xl at the sides of a sideways screen (rekta.css:1593)");
        compare(word.font.pixelSize, Math.floor(Tokens.fluid(Tokens.fontSizeL, 900)));
        compare(word.font.weight, Tokens.fontWeightLight);
        compare(actions.x, Tokens.spaceXl + Math.max(Tokens.tileUnit, word.implicitWidth) + Tokens.spaceS, "the actions from tile column 2");
        compare(actions.width, 900 - actions.x - Tokens.spaceXl - Tokens.touchTarget, "the close button's corner stays free (rekta.css:1226)");
        const lock = button("lock");
        compare(word.y + word.baselineOffset, actions.y + lock.mapToItem(actions, 0, 0).y + lock.baselineOffset, "word and buttons share a baseline");
        const top = Math.min(word.y, actions.y);
        compare(top, Tokens.spaceM, "space-m above");
        compare(part("hairline"), null, "the surface alone parts it from the page");
        compare(banner.height, Math.max(word.y + word.height, actions.y + actions.height) + Tokens.spaceM, "space-m below");
    }

    function test_the_rest_of_the_screen_lies_under_the_shading() {
        sessionBanner.show("");
        const shading = part("shading");
        compare(shading.color, Tokens.color.shading);
        compare(shading.width, 900);
        compare(shading.height, 600);
        compare(shading.opacity, 1);
    }

    function test_too_narrow_for_one_line_the_actions_wrap_below_one_another() {
        scene.width = 640;
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        const actions = part("actions");
        verify(button("systemMonitor").y > button("lock").y, "the last button on a line of its own");
        verify(button("systemMonitor").x + button("systemMonitor").width <= actions.width);
        compare(part("banner").height, actions.y + actions.height + Tokens.spaceM, "the banner grows with them");
    }

    // How much of a part shows once KWin has faded the surface: by its own opacity, the banner's and the surface's.
    function shown(name: string): real {
        return part(name).opacity * sessionBanner.opacity * sessionBanner.surfaceOpacity;
    }

    // KWin's blur behind the surface, which squares the surface's opacity; none once the shading has gone.
    function blur(): real {
        return sessionBanner.shaded ? sessionBanner.surfaceOpacity * sessionBanner.surfaceOpacity : 0;
    }

    function test_it_comes_in_once_8px_with_a_fade_over_duration_moderate_on_ease_landing_and_the_shading_and_blur_alongside() {
        Prefs.motion = "on";
        sessionBanner.entry = 0.5;
        compare(part("banner").mapToItem(sessionBanner, 0, 0).y, -Geometry.bannerShift / 2, "from 8px above");
        sessionBanner.entry = 0;
        const stray = Glide.strayOnWay(testCase, sessionBanner, "entry", () => {
            sessionBanner.show("");
            compare(sessionBanner.entry, 0, "the banner starts away");
            compare(shown("shading"), 0, "and the shading clear");
            compare(blur(), 0, "and nothing blurred");
        }, 1, Tokens.durationModerate, landing);
        verify(stray < 0.03, `strays ${stray}`);
        compare(part("banner").mapToItem(sessionBanner, 0, 0).y, 0);
        compare(shown("shading"), 1);
        compare(blur(), 1);
    }

    function test_shading_blur_and_banner_show_as_one_by_the_banner_s_entry_at_every_point_of_its_way() {
        sessionBanner.show("");
        for (const entry of [0, 0.04, 0.25, 0.5, 0.81, 1]) {
            sessionBanner.entry = entry;
            fuzzyCompare(shown("shading"), entry, 1e-9, `shading at ${entry}`);
            fuzzyCompare(blur(), entry, 1e-9, `blur at ${entry}`);
            fuzzyCompare(shown("banner"), entry, 1e-9, `banner at ${entry}, faded once`);
        }
        verify(!part("shadingIn") && !part("shadingOut"), "the shading has no curve of its own");
    }

    function test_it_leaves_the_way_it_came_over_duration_quick_on_ease_out_and_is_closed_once_gone() {
        Prefs.motion = "on";
        const closed = createTemporaryObject(spyComponent, testCase, {
            target: sessionBanner,
            signalName: "closed"
        });
        sessionBanner.show("");
        tryCompare(sessionBanner, "entry", 1, Tokens.durationShort * 4);
        const stray = Glide.strayOnWay(testCase, sessionBanner, "entry", () => {
            sessionBanner.close();
            verify(sessionBanner.open, "it is open while it leaves");
        }, 0, Tokens.durationQuick, easeOut);
        verify(stray < 0.03, `strays ${stray}`);
        tryCompare(closed, "count", 1, Tokens.durationShort * 4);
        verify(!sessionBanner.open);
        verify(!sessionBanner.visible);
        compare(sessionBanner.entry, 0);
        compare(shown("shading"), 0, "the shading gone with it");
        compare(blur(), 0, "and the blur");
    }

    function test_shown_again_while_it_leaves_it_comes_back() {
        Prefs.motion = "on";
        sessionBanner.show("");
        tryCompare(sessionBanner, "entry", 1, Tokens.durationShort * 4);
        sessionBanner.close();
        part("passage").pause();
        sessionBanner.entry = 0.3;
        const stray = Glide.strayOnWay(testCase, sessionBanner, "entry", () => sessionBanner.show("logout"), 1, 0.7 * Tokens.durationModerate, landing);
        verify(stray < 0.03, `turned round where it stood, strays ${stray}`);
        wait(Tokens.durationShort);
        verify(sessionBanner.open, "it stays");
        verify(button("logout").activeFocus);
    }

    function test_under_reduced_motion_banner_and_shading_stand_at_once_and_go_at_once() {
        Prefs.motion = "off";
        sessionBanner.show("");
        compare(sessionBanner.entry, 1, "in at once");
        compare(part("banner").opacity, 1);
        compare(part("banner").mapToItem(sessionBanner, 0, 0).y, 0);
        compare(shown("shading"), 1);
        compare(blur(), 1);
        sessionBanner.close();
        verify(!sessionBanner.open, "gone at once, never skipped");
        verify(!sessionBanner.visible);
        compare(sessionBanner.surfaceOpacity, 0, "the surface with it");
    }

    function test_shown_for_an_action_the_focus_starts_on_it_and_for_any_other_name_on_sperren() {
        for (const name of actionNames) {
            sessionBanner.show(name);
            verify(button(name).activeFocus, name);
            sessionBanner.close();
        }
        sessionBanner.show("all");
        verify(button("lock").activeFocus, "all");
    }

    function test_opened_by_a_press_no_action_wears_a_ring_until_an_arrow_moves_on() {
        KeyboardHand.pressed();
        sessionBanner.show("");
        verify(button("lock").activeFocus);
        verify(!findChild(button("lock"), "ring").visible);
        keyClick(Qt.Key_Right);
        verify(!button("lock").activeFocus);
        const ringed = actionNames.filter(name => findChild(button(name), "ring").visible);
        compare(ringed.length, 1, "the arrow brings it");
        mouseClick(findChild(sessionBanner, "banner"), 2, 2);
        compare(actionNames.filter(name => findChild(button(name), "ring").visible).length, 0, "a press on the banner takes it");
    }

    function test_escape_closes_it_and_the_focus_goes_back_to_where_it_was() {
        sessionBanner.show("");
        verify(!named("opener").activeFocus, "the banner holds the focus");
        keyClick(Qt.Key_Escape);
        verify(!sessionBanner.open);
        verify(named("opener").activeFocus, "and gives it back");
        compare(asked, [], "nothing acted");
    }

    function test_back_closes_it_by_key_and_by_the_pointers_back_button() {
        sessionBanner.show("");
        keyClick(Qt.Key_Back);
        verify(!sessionBanner.open, "the Back key");
        verify(named("opener").activeFocus);
        sessionBanner.show("");
        mouseClick(part("banner"), 10, 10, Qt.BackButton);
        verify(!sessionBanner.open, "the back button, also over the banner");
        verify(named("opener").activeFocus);
    }

    function test_a_press_on_the_shading_closes_it_and_one_on_the_banner_does_not() {
        const opener = named("opener");
        const clicked = createTemporaryObject(spyComponent, testCase, {
            target: opener,
            signalName: "clicked"
        });
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        const banner = part("banner");
        mouseClick(banner, banner.width - 4, banner.height - 4);
        verify(sessionBanner.open, "a press on the banner beside the buttons");
        mouseClick(sessionBanner, opener.x + opener.width / 2, opener.y + opener.height / 2);
        verify(!sessionBanner.open, "a press on the shading");
        compare(clicked.count, 0, "nothing behind it reacts");
        verify(opener.activeFocus, "the focus goes back");
        compare(asked, []);
    }

    function test_the_arrows_and_tab_go_round_the_buttons() {
        sessionBanner.show("");
        for (let k = 1; k <= actionNames.length; k++) {
            keyClick(Qt.Key_Right);
            verify(button(actionNames[k % actionNames.length]).activeFocus, `→ to ${actionNames[k % actionNames.length]}`);
        }
        keyClick(Qt.Key_Left);
        verify(button("systemMonitor").activeFocus, "← from the first to the last");
        keyClick(Qt.Key_Left);
        verify(button("shutdown").activeFocus, "← to the one before");
        sessionBanner.close();
        sessionBanner.show("");
        for (let k = 1; k < actionNames.length; k++) {
            keyClick(Qt.Key_Tab);
            verify(button(actionNames[k]).activeFocus, `Tab to ${actionNames[k]}`);
        }
        keyClick(Qt.Key_Tab);
        verify(part("close").activeFocus, "Tab from the last action to the close button");
        keyClick(Qt.Key_Right);
        verify(part("close").activeFocus, "the arrows go round the actions only");
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(button("systemMonitor").activeFocus, "Shift+Tab back");
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(button("shutdown").activeFocus, "Shift+Tab back again");
        verify(sessionBanner.open, "and it stays open");
    }

    function test_every_action_acts_from_the_keyboard_and_the_banner_goes() {
        for (let k = 0; k < actionNames.length; k++) {
            sessionBanner.show("");
            for (let step = 0; step < k; step++)
                keyClick(Qt.Key_Right);
            keyClick(k % 2 === 0 ? Qt.Key_Return : Qt.Key_Space);
            if (endingNames.includes(actionNames[k]))
                keyClick(Qt.Key_Return);
            verify(!sessionBanner.open, actionNames[k]);
        }
        lockReply(null);
        activeReply(null, [true]);
        compare(asked, [["run", ["loginctl", "lock-session"]], lockCall, callOf("org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown", "logout"), callOf("org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown", "logoutAndReboot"), callOf("org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown", "logoutAndShutdown"), ["launch", "org.kde.plasma-systemmonitor"], activeCall, greeterCall]);
    }

    function test_a_click_acts_and_the_banner_goes() {
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        mouseClick(button("lock"));
        verify(!sessionBanner.open);
        asked = [];
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        mouseClick(button("logout"));
        verify(sessionBanner.open, "logging out waits");
        mouseClick(part("cancel"));
        verify(sessionBanner.open, "and so does being taken back");
        compare(asked, []);
        mouseClick(button("systemMonitor"));
        verify(!sessionBanner.open);
        compare(asked, [["launch", "org.kde.plasma-systemmonitor"]]);
    }

    function test_each_action_calls_exactly_its_command_or_method() {
        const expected = {
            lock: [["run", ["loginctl", "lock-session"]]],
            logout: [callOf("org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown", "logout")],
            reboot: [callOf("org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown", "logoutAndReboot")],
            shutdown: [callOf("org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown", "logoutAndShutdown")],
            systemMonitor: [["launch", "org.kde.plasma-systemmonitor"]]
        };
        for (const name of Object.keys(expected)) {
            asked = [];
            button(name).click();
            if (endingNames.includes(name))
                runOut();
            compare(asked, expected[name], name);
        }
    }

    function test_starting_the_system_monitor_says_an_app_has_started() {
        const launched = createTemporaryObject(spyComponent, testCase, {
            target: findChild(scene, "sessionActions"),
            signalName: "launched"
        });
        button("lock").click();
        compare(launched.count, 0, "a lock starts no app");
        button("systemMonitor").click();
        compare(launched.count, 1);
    }

    function sessionActions(): var {
        return named("sessionActions");
    }

    function toastSays(): string {
        const toast = named("toaster").open;
        return toast ? `${toast.status}: ${toast.text}` : "none";
    }

    function test_choosing_benutzer_wechseln_takes_the_shading_away_at_once_and_the_banner_leaves_as_a_sheet_does() {
        Prefs.motion = "on";
        sessionBanner.show("");
        tryCompare(sessionBanner, "entry", 1, Tokens.durationShort * 4);
        button("switchUser").click();
        verify(!sessionBanner.shaded, "the host's blur goes with it");
        verify(!part("shading").visible, "in the same frame, without a fade");
        compare(blur(), 0, "the blur in the same frame");
        verify(sessionBanner.open, "the banner is still on its way up");
        tryVerify(() => sessionBanner.entry < 1, Tokens.durationShort * 4, "on its way");
        fuzzyCompare(shown("banner"), sessionBanner.entry, 1e-9, "the banner faded once, as before");
        tryVerify(() => part("banner").mapToItem(sessionBanner, 0, 0).y < 0, Tokens.durationShort * 4, "back up, as a sheet leaves");
        tryVerify(() => !sessionBanner.open, Tokens.durationShort * 4);
        sessionBanner.show("");
        verify(sessionBanner.shaded && part("shading").visible, "shown again, it is shaded again");
    }

    function test_the_other_actions_leave_the_shading_to_fade_with_the_banner() {
        Prefs.motion = "on";
        for (const name of ["lock", "logout", "reboot", "shutdown", "systemMonitor"]) {
            sessionBanner.show("");
            tryCompare(sessionBanner, "entry", 1, Tokens.durationShort * 4);
            button(name).click();
            if (endingNames.includes(name))
                runOut();
            verify(part("shading").visible && sessionBanner.shaded, name);
            tryVerify(() => !sessionBanner.open, Tokens.durationShort * 4);
        }
    }

    function test_the_windows_step_back_at_rektas_pace_while_the_session_is_still_open_and_only_then_it_locks() {
        Prefs.motion = "on";
        const locks = Glide.record(testCase, "asked");
        const began = Date.now();
        button("switchUser").click();
        verify(sessionActions().leaving, "the host shows its clear surface");
        verify(sessionActions().windowsBack, "holding the keyboard, so the windows step back");
        compare(asked, [], "nothing is locked at once");
        tryCompare(testCase, "asked", [lockCall], Tokens.durationModerate * 3);
        verify(locks[0].at - began >= 0.8 * Tokens.durationModerate, "nothing is locked while they step back");
        verify(sessionActions().windowsBack, "they stand back while it locks");
    }

    function test_it_locks_then_asks_whether_the_session_is_locked_and_only_then_asks_for_the_greeter_of_its_seat() {
        button("switchUser").click();
        compare(asked, [lockCall], "the lock alone, until it is done");
        lockReply(null, []);
        compare(asked, [lockCall, activeCall], "then whether it holds, until that is answered");
        activeReply(null, [true]);
        compare(asked, [lockCall, activeCall, greeterCall], "then the greeter, on the system bus, at the seat's path");
        verify(!sessionActions().leaving, "the surface goes under the lock");
        verify(!sessionActions().windowsBack, "and the windows stand in front again for whoever comes back");
        compare(toastSays(), "none");
    }

    function test_when_the_session_does_not_lock_it_stays_the_windows_come_forward_and_a_toast_says_why() {
        Prefs.motion = "on";
        const failures = {
            "the lock fails": [["org.freedesktop.DBus.Error.ServiceUnknown: no screen locker"]],
            "the lock does not hold": [[null, []], [null, [false]]],
            "the question fails": [[null, []], ["org.freedesktop.DBus.Error.NoReply: no answer", []]]
        };
        for (const [failure, replies] of Object.entries(failures)) {
            asked = [];
            named("toaster").dismiss();
            button("switchUser").click();
            tryCompare(testCase, "asked", [lockCall], Tokens.durationModerate * 3, failure);
            lockReply(...replies[0]);
            if (replies.length > 1)
                activeReply(...replies[1]);
            verify(!asked.some(call => call[5] === "SwitchToGreeter"), `${failure}: no greeter`);
            verify(!sessionActions().windowsBack, `${failure}: the surface hands the keyboard over`);
            verify(sessionActions().leaving, `${failure}: and stays while the windows come forward`);
            compare(toastSays(), "error: nicht gewechselt: die sitzung ließ sich nicht sperren.", failure);
            tryCompare(sessionActions(), "leaving", false, Tokens.durationModerate * 3, failure);
        }
    }

    function test_under_reduced_motion_nothing_moves_and_the_lock_follows_at_once() {
        Prefs.motion = "off";
        button("switchUser").click();
        verify(sessionActions().windowsBack, "the windows stand back at once");
        compare(asked, [lockCall], "and the lock follows at once");
        lockReply("org.freedesktop.DBus.Error.ServiceUnknown: no screen locker");
        verify(!sessionActions().leaving, "failed, the windows stand in front at once");
        compare(toastSays(), "error: nicht gewechselt: die sitzung ließ sich nicht sperren.");
        asked = [];
        button("switchUser").click();
        lockReply(null, []);
        activeReply(null, [true]);
        compare(asked, [lockCall, activeCall, greeterCall]);
        verify(!sessionActions().leaving);
    }

    function test_without_a_seat_benutzer_wechseln_cannot_act_and_says_why() {
        scene.seatPath = "";
        sessionBanner.show("switchUser");
        const switchUser = button("switchUser");
        compare(switchUser.disabledReason, "Der Anmeldemanager bietet keinen Wechsel an.");
        verify(switchUser.activeFocus, "it stays focusable");
        keyClick(Qt.Key_Return);
        switchUser.click();
        compare(asked, [], "it does nothing");
        verify(sessionBanner.open, "and the banner stays");
        const why = part("why");
        verify(why.visible);
        compare(why.text, "Der Anmeldemanager bietet keinen Wechsel an.");
        waitForRendering(sessionBanner);
        const last = button("systemMonitor");
        compare(why.x, last.x + last.width + Tokens.spaceS, "after the last button, never over them");
    }

    // AppEntries hands a new record of the system monitor whenever any app comes or goes.
    function test_a_new_record_of_the_system_monitor_keeps_the_actions_and_its_buttons_and_starts_from_the_new_one() {
        const actions = sessionActions().actions;
        const kept = button("systemMonitor");
        scene.systemMonitor = {
            id: "org.kde.plasma-systemmonitor-renewed"
        };
        verify(sessionActions().actions === actions, "the same actions");
        verify(button("systemMonitor") === kept, "the same button");
        kept.click();
        compare(asked, [["launch", "org.kde.plasma-systemmonitor-renewed"]]);
        scene.systemMonitor = null;
        verify(sessionActions().actions !== actions, "made anew as it goes");
        compare(button("systemMonitor").disabledReason, "Der Systemmonitor ist nicht installiert.");
        scene.systemMonitor = {
            id: "org.kde.plasma-systemmonitor"
        };
        compare(button("systemMonitor").disabledReason, "", "and as it comes back");
    }

    function test_without_the_system_monitor_its_button_cannot_act_and_says_why() {
        scene.systemMonitor = null;
        sessionBanner.show("systemMonitor");
        compare(button("systemMonitor").disabledReason, "Der Systemmonitor ist nicht installiert.");
        keyClick(Qt.Key_Space);
        compare(asked, []);
        verify(sessionBanner.open);
        compare(part("why").text, "Der Systemmonitor ist nicht installiert.");
    }

    readonly property string reportLink: "https://localhost/board"

    function reportFileFor(url: var): string {
        return JSON.stringify({
            url: url
        });
    }

    function actionsShown(): var {
        return sessionActions().actions.map(action => action.name);
    }

    function test_without_a_report_file_or_without_a_web_link_in_it_there_is_no_problem_melden() {
        const files = ["", "{", "[]", "null", "{}", reportFileFor(3), reportFileFor(""), reportFileFor("localhost/board"), reportFileFor("file:///etc/hostname"), reportFileFor("--help"), reportFileFor("https:// localhost/board")];
        for (const file of files) {
            scene.reportFile = file;
            compare(actionsShown(), actionNames, file);
        }
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        compare(button("reportProblem"), null);
    }

    function test_with_a_web_link_in_the_report_file_problem_melden_stands_quiet_right_after_systemmonitor() {
        scene.width = 1600;
        scene.reportFile = reportFileFor(reportLink);
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        compare(actionsShown(), [...actionNames, "reportProblem"]);
        const report = button("reportProblem");
        const systemMonitor = button("systemMonitor");
        compare(report.text, "problem melden");
        compare(report.variant, "quiet");
        compare(report.x + report.leftPadding - (systemMonitor.x + systemMonitor.width), Tokens.spaceS, "in the system monitor's group");
        verify(button("lock").activeFocus, "sperren keeps the focus");
    }

    function test_problem_melden_opens_exactly_the_link_says_an_app_has_started_and_the_banner_goes() {
        const launched = createTemporaryObject(spyComponent, testCase, {
            target: sessionActions(),
            signalName: "launched"
        });
        scene.reportFile = reportFileFor(reportLink);
        sessionBanner.show("reportProblem");
        keyClick(Qt.Key_Return);
        verify(!sessionBanner.open);
        compare(asked, [["open", reportLink]]);
        compare(launched.count, 1, "the Start steps aside for the browser");
        asked = [];
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        mouseClick(button("reportProblem"));
        verify(!sessionBanner.open);
        compare(asked, [["open", reportLink]]);
    }

    function test_problem_melden_follows_the_report_file_as_it_appears_changes_and_goes() {
        sessionBanner.show("");
        compare(actionsShown(), actionNames);
        scene.reportFile = reportFileFor(reportLink);
        compare(actionsShown(), [...actionNames, "reportProblem"], "appears while the banner is open");
        scene.reportFile = reportFileFor("http://localhost/other");
        waitForRendering(sessionBanner);
        button("reportProblem").click();
        compare(asked, [["open", "http://localhost/other"]]);
        scene.reportFile = "";
        compare(actionsShown(), actionNames, "gone with the file");
    }

    function at(ms) {
        time = 1000000 + ms;
        sessionBanner.advance();
    }

    // The countdown's window is over.
    function runOut() {
        time += 5000;
        sessionBanner.advance();
    }

    function startCountdown(name: string) {
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        button(name).click();
    }

    readonly property var shutdownCall: callOf("org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown", "logoutAndShutdown")

    function test_the_actions_stand_in_three_groups_space_l_apart_and_none_is_framed_in_the_error_colour() {
        scene.width = 1600;
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        const gap = (from, to) => button(to).x + button(to).leftPadding - (button(from).x + button(from).width);
        compare(gap("lock", "switchUser"), Tokens.spaceS);
        compare(gap("switchUser", "logout"), Tokens.spaceL);
        compare(gap("logout", "reboot"), Tokens.spaceS);
        compare(gap("reboot", "shutdown"), Tokens.spaceS);
        compare(gap("shutdown", "systemMonitor"), Tokens.spaceL);
        for (const name of actionNames.slice(1)) {
            compare(findChild(button(name), "frame").border.color.a, 0, `${name} is quiet, without a frame`);
            compare(findChild(button(name), "fill").color.a, 0, `${name} is never filled`);
        }
    }

    function test_sperren_benutzer_wechseln_and_neu_starten_carry_their_icon_before_the_word_and_the_others_none() {
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        compare(actionNames.map(name => button(name).icon), ["lock", "user", "", "refresh", "", ""]);
        for (const name of actionNames) {
            const glyph = findChild(button(name), "glyph");
            const label = findChild(button(name), "label");
            compare(glyph.visible, button(name).icon !== "", name);
            if (glyph.visible)
                compare(glyph.x + glyph.width + Tokens.spaceS, label.x, `${name}: the icon space-s before the word`);
        }
    }

    function test_a_quiet_close_button_named_schliessen_stands_space_xs_from_the_top_and_trailing_edge() {
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        const close = part("close");
        const banner = part("banner");
        const corner = close.mapToItem(banner, 0, 0);
        compare(corner.x, banner.width - Tokens.spaceXs - close.width);
        compare(corner.y, Tokens.spaceXs);
        compare(close.variant, "quiet");
        compare(close.icon, "close");
        compare(close.text, "");
        compare(close.Accessible.name, "schließen");
        verify(close.visible);
    }

    function test_a_press_on_the_close_button_closes_it_and_the_focus_goes_back() {
        sessionBanner.show("");
        waitForRendering(sessionBanner);
        mouseClick(part("close"));
        verify(!sessionBanner.open);
        verify(named("opener").activeFocus);
        compare(asked, []);
    }

    function test_the_close_button_closes_it_from_the_keyboard_and_the_focus_goes_back() {
        for (const key of [Qt.Key_Space, Qt.Key_Return]) {
            sessionBanner.show("systemMonitor");
            keyClick(Qt.Key_Tab);
            verify(part("close").activeFocus, key);
            keyClick(key);
            verify(!sessionBanner.open, key);
            verify(named("opener").activeFocus, key);
        }
        compare(asked, []);
    }

    function test_during_the_countdown_the_close_button_first_takes_it_back_and_then_closes() {
        startCountdown("shutdown");
        mouseClick(part("close"));
        verify(sessionBanner.open, "back at the actions");
        verify(!part("countdown").visible);
        verify(button("shutdown").activeFocus, "on the action chosen");
        mouseClick(part("close"));
        verify(!sessionBanner.open);
        runOut();
        compare(asked, [], "nothing acted");
    }

    function test_choosing_ausschalten_counts_down_in_whole_seconds_and_acts_only_when_the_five_seconds_are_up() {
        startCountdown("shutdown");
        verify(sessionBanner.open, "the banner stays");
        compare(part("countdownText").text, "ausschalten in 5 ·");
        compare(part("cancel").text, "abbrechen");
        compare(part("tick").interval, 1000);
        verify(part("countdown").visible);
        compare(part("actions").opacity, 0, "the actions are away");
        at(1000);
        compare(part("countdownText").text, "ausschalten in 4 ·");
        at(4600);
        compare(part("countdownText").text, "ausschalten in 1 ·");
        compare(asked, [], "nothing yet");
        at(5000);
        compare(asked, [shutdownCall]);
        verify(!sessionBanner.open);
    }

    function test_the_line_runs_down_with_the_time_left_under_motion() {
        startCountdown("shutdown");
        // Motion switched on before the countdown would glide the line from full towards an empty one meanwhile.
        Prefs.motion = "on";
        const line = part("line");
        verify(line.visible);
        compare(line.height, Geometry.toastLine);
        compare(line.transform[0].xScale, 1);
        at(2000);
        tryCompare(line.transform[0], "xScale", 0.6, 2 * Tokens.durationLong);
    }

    function test_under_reduced_motion_the_line_stands_while_the_figure_keeps_counting() {
        startCountdown("shutdown");
        at(3000);
        compare(part("line").transform[0].xScale, 1);
        compare(part("countdownText").text, "ausschalten in 2 ·");
    }

    function test_escape_cancel_and_a_press_beside_take_it_back_without_acting() {
        const takeBack = [() => keyClick(Qt.Key_Escape), () => mouseClick(part("cancel")), () => mouseClick(sessionBanner, 5, scene.height - 5)];
        for (const cancel of takeBack) {
            startCountdown("reboot");
            verify(part("countdown").visible);
            cancel();
            verify(sessionBanner.open, "back at the actions");
            verify(!part("countdown").visible);
            compare(part("actions").opacity, 1);
            verify(button("reboot").activeFocus, "on the action chosen");
            at(10000);
            compare(asked, [], "and the time running out does nothing");
            sessionBanner.close();
        }
    }

    function test_a_held_enter_does_not_skip_the_window_its_repeats_do_nothing() {
        startCountdown("shutdown");
        for (let repeat = 0; repeat < 5; repeat++)
            sessionBanner.keyPressed({
                key: repeat % 2 === 0 ? Qt.Key_Return : Qt.Key_Enter,
                isAutoRepeat: true,
                accepted: false
            });
        compare(asked, [], "nothing called");
        verify(sessionBanner.open && sessionBanner.counting !== null, "the countdown keeps running");
        at(5000);
        compare(asked, [shutdownCall], "and ends when its time is up");
    }

    function test_enter_again_acts_at_once() {
        startCountdown("shutdown");
        at(1000);
        keyClick(Qt.Key_Return);
        compare(asked, [shutdownCall]);
        verify(!sessionBanner.open);
    }

    function test_the_banner_shown_again_drops_a_countdown() {
        startCountdown("shutdown");
        sessionBanner.show("shutdown");
        verify(!part("countdown").visible);
        at(10000);
        compare(asked, []);
    }

    function test_lock_switch_user_and_system_monitor_still_act_at_once() {
        for (const name of ["lock", "systemMonitor", "switchUser"]) {
            startCountdown(name);
            verify(!sessionBanner.open, name);
        }
        compare(asked.length, 3);
    }

    function test_contact_sheet_of_the_countdown_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            Prefs.density = "compact";
            startCountdown("shutdown");
            at(1500);
            waitForRendering(scene);
            grabImage(scene).save(`session-countdown-sheet-${theme}.png`);
            sessionBanner.close();
        }
    }

    function test_contact_sheet_of_the_banner_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            Prefs.density = "compact";
            scene.reportFile = reportFileFor(reportLink);
            sessionBanner.show("");
            waitForRendering(scene);
            grabImage(scene).save(`session-sheet-${theme}.png`);
            scene.reportFile = "";
            scene.seatPath = "";
            scene.systemMonitor = null;
            waitForRendering(scene);
            grabImage(scene).save(`session-sheet-${theme}-unavailable.png`);
            scene.seatPath = seat;
            scene.systemMonitor = {
                id: "org.kde.plasma-systemmonitor"
            };
            sessionBanner.close();
            verify(!sessionBanner.open, theme);
        }
    }
}
