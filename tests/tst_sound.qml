pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Notices
import RektaShell.DBus
import "../shell/services"

// When the shell sounds and what it asks libcanberra for; no sound plays here.
TestCase {
    id: testCase

    name: "Sound"

    property SoundBoard board
    // The wall clock the board reads, in ms.
    property double time: 0
    // What the board asked play-sound.sh for, and whether as a sound of the notification's own.
    property var commands: []
    property var owned: []
    readonly property string lockerInterface: `<interface name="org.freedesktop.ScreenSaver">
        <method name="GetActive"><arg type="b" direction="out"/></method>
        <signal name="ActiveChanged"><arg type="b"/></signal>
    </interface>`

    Component {
        id: boardComponent

        SoundBoard {
            clock: () => testCase.time
            onRun: (sound, own) => {
                testCase.commands.push(sound);
                testCase.owned.push(own);
            }
        }
    }

    // The screen locker as a stand-in on the private bus.
    Component {
        id: lockerComponent

        DBusConnection {
            property bool active: false

            property bool broken: false

            handler: (path, iface, member) => {
                if (broken)
                    throw new Error("broken");
                return active;
            }
        }
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    Component {
        id: lockStateComponent

        LockState {}
    }

    function init() {
        time = 1000000;
        commands = [];
        owned = [];
        board = createTemporaryObject(boardComponent, testCase);
    }

    function notice(hints = {}, urgency = NoticeBoard.Normal): var {
        return { hints, urgency };
    }

    // The next event comes once every figure has ended.
    function later() {
        time += 5000;
    }

    // Rekta's table (docs/sound.md, "When it is silent"), as the names of the sounds: "" is silence.
    function test_each_event_sounds_quieter_or_not_at_all_as_the_table_says_data() {
        const arrival = ["message-new-instant", "message-new-instant-quiet"];
        const critical = ["message-attention", "message-attention-quiet"];
        const refusal = ["dialog-error", "dialog-error-quiet"];
        const volume = "audio-volume-change";
        return [
            { tag: "calm", situation: "", arrival: arrival[0], critical: critical[0], refusal: refusal[0], volume },
            { tag: "music", situation: "musicPlays", arrival: arrival[1], critical: critical[0], refusal: refusal[0], volume },
            { tag: "call", situation: "inCall", arrival: "", critical: critical[1], refusal: refusal[1], volume },
            { tag: "do not disturb", situation: "doNotDisturb", arrival: "", critical: critical[0], refusal: refusal[0], volume },
            { tag: "full screen", situation: "fullScreen", arrival: "", critical: critical[0], refusal: refusal[0], volume },
            { tag: "locked", situation: "locked", arrival: "", critical: "", refusal: "", volume }
        ];
    }

    function test_each_event_sounds_quieter_or_not_at_all_as_the_table_says(row) {
        if (row.situation)
            board[row.situation] = true;
        const heard = event => {
            commands = [];
            event();
            return commands;
        };
        const expected = name => name ? [["rekta", name]] : [];
        compare(heard(() => board.arrived(notice())), expected(row.arrival));
        compare(heard(() => board.arrived(notice({}, NoticeBoard.Critical))), expected(row.critical));
        compare(heard(() => board.refused()), expected(row.refusal));
        compare(heard(() => board.volumeSet()), expected(row.volume));
    }

    function test_of_several_situations_the_most_silent_counts() {
        board.musicPlays = true;
        board.doNotDisturb = true;
        board.arrived(notice());
        compare(commands, [], "do not disturb silences what music makes quieter");
        board.inCall = true;
        board.arrived(notice({}, NoticeBoard.Critical));
        compare(commands, [["rekta", "message-attention-quiet"]]);
        later();
        board.locked = true;
        board.arrived(notice({}, NoticeBoard.Critical));
        compare(commands.length, 1);
    }

    function test_a_notifications_own_sound_goes_before_the_figure_and_is_silent_where_the_figure_is() {
        board.arrived(notice({ "sound-name": "message-new-email" }));
        later();
        board.arrived(notice({ "sound-file": "/sounds/ding.oga" }));
        compare(commands, [["rekta", "message-new-instant", "message-new-email", ""], ["rekta", "message-new-instant", "", "/sounds/ding.oga"]]);
        compare(owned, [true, true]);
        commands = [];
        later();
        board.musicPlays = true;
        board.arrived(notice({ "sound-name": "message-new-email" }));
        compare(commands, [["rekta", "message-new-instant-quiet", "message-new-email-quiet", ""]]);
        later();
        board.inCall = true;
        board.arrived(notice({ "sound-name": "message-new-email" }));
        board.arrived(notice({ "sound-file": "/sounds/ding.oga" }));
        compare(commands.length, 1);
    }

    function test_a_burst_of_notifications_with_their_own_sound_plays_the_first_alone() {
        for (let i = 0; i < 8; i++)
            board.arrived(notice({ "sound-name": "message-new-email" }));
        compare(commands.length, 1);
        later();
        board.arrived(notice({ "sound-name": "message-new-email" }));
        compare(commands.length, 2);
    }

    function test_while_an_own_sound_still_plays_the_next_notification_gets_the_figure() {
        board.ownPlays = true;
        board.arrived(notice({ "sound-file": "/sounds/long.oga" }));
        compare(commands, [["rekta", "message-new-instant"]]);
        compare(owned, [false]);
    }

    function test_a_clock_set_back_does_not_keep_the_shell_silent() {
        board.arrived(notice());
        board.volumeSet();
        time -= 3600000;
        board.arrived(notice());
        board.volumeSet();
        compare(commands.length, 4);
    }

    function test_a_notification_that_asks_for_no_sound_gets_none() {
        board.arrived(notice({ "suppress-sound": true }));
        board.arrived(notice({ "suppress-sound": true, "sound-name": "bell" }, NoticeBoard.Critical));
        compare(commands, []);
    }

    function test_a_kde_programs_event_gets_the_figure_with_its_name_so_the_script_can_ask_whether_it_plays_its_own() {
        board.arrived(notice({ "x-kde-appname": "plasma_workspace", "x-kde-eventId": "warning" }));
        compare(commands, [["rekta", "message-new-instant", "", "", "plasma_workspace", "warning"]]);
        compare(owned, [false]);
        later();
        board.arrived(notice({ "x-kde-appname": "trash", "x-kde-eventId": "Trash: emptied" }));
        compare(commands[1], ["rekta", "message-new-instant", "", "", "trash", "Trash: emptied"], "an event's name holds anything");
        for (const program of ["../../etc", "a/b", "-x", ""]) {
            later();
            commands = [];
            board.arrived(notice({ "x-kde-appname": program, "x-kde-eventId": "warning" }));
            compare(commands, [["rekta", "message-new-instant"]], `"${program}" is no program's name`);
        }
    }

    function test_the_switch_and_plasmas_own_each_silence_everything() {
        for (const turn of ["on", "allowed"]) {
            board[turn] = false;
            board.arrived(notice({}, NoticeBoard.Critical));
            board.arrived(notice({ "sound-name": "bell" }));
            board.refused();
            board.volumeSet();
            compare(commands, [], turn);
            board[turn] = true;
        }
        board.refused();
        compare(commands.length, 1);
    }

    function test_an_event_that_repeats_while_its_figure_sounds_does_not_begin_it_again_and_another_event_does() {
        board.arrived(notice());
        time += 549;
        board.arrived(notice());
        compare(commands.length, 1);
        board.arrived(notice({}, NoticeBoard.Critical));
        compare(commands.length, 2, "the critical one is a figure of its own");
        time += 1;
        board.arrived(notice());
        compare(commands.length, 3);
    }

    function test_the_last_volume_set_sounds_too_once_the_figure_before_it_has_ended() {
        board.clock = () => Date.now();
        board.volumeSet();
        board.volumeSet();
        board.volumeSet();
        compare(commands.length, 1);
        tryVerify(() => commands.length === 2);
        wait(500);
        compare(commands.length, 2, "once, however many steps there were");
    }

    function test_the_theme_and_the_switch_come_from_kdeglobals_and_the_session_default_is_rekta() {
        compare(Sound.theme(""), "rekta");
        compare(Sound.theme("[General]\nTheme=breeze\n[Sounds]\nEnable=true\nTheme[$i]=freedesktop\n"), "freedesktop");
        verify(Sound.enabled(""));
        verify(Sound.enabled("[Sounds]\nEnable=true\n"));
        verify(!Sound.enabled("[Sounds]\nEnable=false\n"));
        verify(Sound.enabled("[Other]\nEnable=false\n"));
        board.theme = "ocean";
        board.refused();
        compare(commands, [["ocean", "dialog-error"]]);
    }

    function locker(properties: var): var {
        const created = createTemporaryObject(lockerComponent, testCase, properties);
        verify(created.own("org.freedesktop.ScreenSaver", "/ScreenSaver", testCase.lockerInterface));
        return created;
    }

    function tell(from: var, value: var, signature = "b") {
        verify(from.emitSignal("/ScreenSaver", "org.freedesktop.ScreenSaver", "ActiveChanged", [value], signature));
    }

    function test_the_lock_is_known_from_the_start_and_followed_both_ways() {
        const screen = locker({ active: true });
        const state = createTemporaryObject(lockStateComponent, testCase);
        tryVerify(() => state.locked);
        tell(screen, false);
        tryVerify(() => !state.locked);
        tell(screen, true);
        tryVerify(() => state.locked);
    }

    function test_a_locker_that_leaves_locks_nothing_and_the_next_one_is_asked() {
        const screen = locker({ active: true });
        const state = createTemporaryObject(lockStateComponent, testCase);
        tryVerify(() => state.locked);
        screen.destroy();
        tryVerify(() => !state.locked);
        locker({ active: true });
        tryVerify(() => state.locked);
    }

    function test_another_program_that_leaves_the_bus_unlocks_nothing() {
        locker({ active: true });
        const state = createTemporaryObject(lockStateComponent, testCase);
        tryVerify(() => state.locked);
        const changes = createTemporaryObject(spyComponent, testCase, { target: state, signalName: "lockedChanged" });
        const heard = createTemporaryObject(spyComponent, testCase, { target: state.bus, signalName: "received" });
        const other = createTemporaryObject(lockerComponent, testCase);
        verify(other.own("org.example.Other", "/Other", testCase.lockerInterface));
        other.destroy();
        tryVerify(() => heard.signalArguments.some(([sender, path, iface, member, args]) => args[0] === "org.example.Other" && args[2] === ""));
        compare(changes.count, 0);
    }

    function test_a_locker_that_answers_with_an_error_locks_nothing() {
        const screen = locker({ active: true });
        const state = createTemporaryObject(lockStateComponent, testCase);
        tryVerify(() => state.locked);
        screen.broken = true;
        state.refresh();
        tryVerify(() => !state.locked);
    }

    function test_only_a_true_value_locks() {
        const screen = locker({ active: false });
        const state = createTemporaryObject(lockStateComponent, testCase);
        const changes = createTemporaryObject(spyComponent, testCase, { target: state, signalName: "lockedChanged" });
        const heard = createTemporaryObject(spyComponent, testCase, { target: state.bus, signalName: "received" });
        tell(screen, "yes", "s");
        tryVerify(() => heard.count >= 1);
        compare(changes.count, 0);
        tell(screen, true);
        tryCompare(changes, "count", 1);
        verify(state.locked);
    }
}
