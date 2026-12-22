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
    property var commands: []
    readonly property string lockerInterface: `<interface name="org.freedesktop.ScreenSaver">
        <method name="GetActive"><arg type="b" direction="out"/></method>
        <signal name="ActiveChanged"><arg type="b"/></signal>
    </interface>`

    Component {
        id: boardComponent

        SoundBoard {
            unlessKdePlays: "/shell/unless-kde-plays.sh"
            clock: () => testCase.time
            onRun: command => testCase.commands.push(command)
        }
    }

    // The screen locker as a stand-in on the private bus.
    Component {
        id: lockerComponent

        DBusConnection {
            property bool active: false

            handler: (path, iface, member) => member === "GetActive" ? active : undefined
        }
    }

    Component {
        id: lockStateComponent

        LockState {}
    }

    function init() {
        time = 1000000;
        commands = [];
        board = createTemporaryObject(boardComponent, testCase);
    }

    function canberra(sound: string, theme = "rekta"): var {
        return ["canberra-gtk-play", `--property=canberra.xdg-theme.name=${theme}`, "--cache-control=never", sound];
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
        const expected = name => name ? [canberra(`--id=${name}`)] : [];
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
        compare(commands, [canberra("--id=message-attention-quiet")]);
        later();
        board.locked = true;
        board.arrived(notice({}, NoticeBoard.Critical));
        compare(commands.length, 1);
    }

    function test_a_notifications_own_sound_plays_in_place_of_the_figure_and_is_silent_where_the_figure_is() {
        board.arrived(notice({ "sound-name": "message-new-email" }));
        board.arrived(notice({ "sound-file": "/sounds/ding.oga" }));
        compare(commands, [canberra("--id=message-new-email"), canberra("--file=/sounds/ding.oga")]);
        commands = [];
        board.musicPlays = true;
        board.arrived(notice({ "sound-name": "message-new-email" }));
        compare(commands, [canberra("--id=message-new-email-quiet")]);
        board.inCall = true;
        board.arrived(notice({ "sound-name": "message-new-email" }));
        board.arrived(notice({ "sound-file": "/sounds/ding.oga" }));
        compare(commands.length, 1);
    }

    function test_a_notification_that_asks_for_no_sound_gets_none() {
        board.arrived(notice({ "suppress-sound": true }));
        board.arrived(notice({ "suppress-sound": true, "sound-name": "bell" }, NoticeBoard.Critical));
        compare(commands, []);
    }

    function test_a_kde_programs_event_gets_the_figure_only_through_the_script_that_asks_whether_it_plays_its_own() {
        board.arrived(notice({ "x-kde-appname": "plasma_workspace", "x-kde-eventId": "warning" }));
        compare(commands, [["/bin/sh", "/shell/unless-kde-plays.sh", "plasma_workspace", "warning"].concat(canberra("--id=message-new-instant"))]);
        for (const program of ["../../etc", "a/b", "-x", ""]) {
            later();
            commands = [];
            board.arrived(notice({ "x-kde-appname": program, "x-kde-eventId": "warning" }));
            compare(commands, [canberra("--id=message-new-instant")], `"${program}" is no program's name`);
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
        compare(commands, [canberra("--id=dialog-error", "ocean")]);
    }

    function test_the_lock_is_known_from_the_start_and_followed_both_ways() {
        const locker = createTemporaryObject(lockerComponent, testCase, { active: true });
        verify(locker.own("org.freedesktop.ScreenSaver", "/ScreenSaver", testCase.lockerInterface));
        const state = createTemporaryObject(lockStateComponent, testCase);
        tryVerify(() => state.locked);
        const tell = active => locker.emitSignal("/ScreenSaver", "org.freedesktop.ScreenSaver", "ActiveChanged", [active], "b");
        tell(false);
        tryVerify(() => !state.locked);
        tell(true);
        tryVerify(() => state.locked);
    }
}
