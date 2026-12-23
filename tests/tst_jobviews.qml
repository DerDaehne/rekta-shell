pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import DBusCounterpart
import Notices
import Rekta
import RektaShell.DBus
import "../shell/services"

TestCase {
    id: testCase

    name: "JobViews"
    visible: true
    when: windowShown
    width: 600
    height: 400

    readonly property string server: "org.kde.JobViewServer"
    readonly property string uiServer: "org.kde.kuiserver"
    readonly property string view: "org.kde.JobViewV3"
    // The wall clock the toasts run against, in ms.
    property double time: 0
    property JobViews views
    property NoticeBoard board
    property Toaster toaster
    // The program that copies, on a connection of its own.
    property DBusConnection app

    Counterpart {
        id: counterpart
    }

    Component {
        id: sceneComponent

        Item {
            width: 600
            height: 400

            Toaster {
                id: region

                objectName: "toaster"
                width: parent.width
                clock: () => testCase.time
            }

            NoticeBoard {
                id: noticeBoard

                objectName: "board"
                toaster: region
            }

            JobViews {
                objectName: "views"
                sessionDesktop: "rekta"
                onArrived: job => noticeBoard.arrive(job)
            }
        }
    }

    Component {
        id: viewsComponent

        JobViews {}
    }

    Component {
        id: connectionComponent

        DBusConnection {}
    }

    // What the shell plays of the board, as the names of the sounds.
    Component {
        id: soundsComponent

        SoundBoard {
            id: sounds

            property list<string> heard: []

            onRun: sound => heard.push(sound[1])

            readonly property Connections wiring: Connections {
                target: testCase.board

                function onSounding(notification) {
                    sounds.arrived(notification);
                }

                function onWorkFailed() {
                    sounds.refused();
                }
            }
        }
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        // The views of an earlier test may still hold the names until their deferred destruction has run.
        tryVerify(() => counterpart.nameOwner(server) === "" && counterpart.nameOwner(uiServer) === "");
        time = 0;
        const scene = createTemporaryObject(sceneComponent, testCase);
        views = findChild(scene, "views");
        board = findChild(scene, "board");
        toaster = findChild(scene, "toaster");
        app = createTemporaryObject(connectionComponent, testCase);
        tryVerify(() => counterpart.nameOwner(server) !== "" && counterpart.nameOwner(uiServer) !== "");
    }

    function callFrom(bus, service, path, iface, member, args, signature) {
        let answer = null;
        bus.call(service, path, iface, member, args, signature, (error, values) => answer = { error, values });
        tryVerify(() => answer !== null);
        return answer;
    }

    function requestView(capabilities, hints, bus) {
        const answer = callFrom(bus ?? app, server, "/JobViewServer", "org.kde.JobViewServerV2", "requestView", ["org.kde.dolphin", capabilities ?? 0, hints ?? {}], "sia{sv}");
        compare(answer.error, null);
        return answer.values[0];
    }

    function update(path, properties, bus) {
        compare(callFrom(bus ?? app, server, path, view, "update", [properties], "a{sv}").error, null);
    }

    function terminate(path, errorCode, errorMessage) {
        compare(callFrom(app, server, path, view, "terminate", [errorCode, errorMessage, {}], "usa{sv}").error, null);
    }

    // A copy that has told the shell about itself, and its row.
    function copying(capabilities, properties) {
        const path = requestView(capabilities ?? 3);
        update(path, Object.assign({ title: "Kopieren", percent: 40 }, properties ?? {}));
        tryVerify(() => board.rows.length === 1);
        return { path, job: board.rows[0].notification, row: board.rows[0] };
    }

    function test_in_the_rekta_session_the_shell_owns_the_job_view_server_and_kuiserver() {
        const introspection = callFrom(app, uiServer, "/JobViewServer", "org.freedesktop.DBus.Introspectable", "Introspect", [], "");
        verify(introspection.values[0].includes('interface name="org.kde.JobViewServerV2"'), "KIO picks the V2 server from kuiserver's introspection");
        compare(callFrom(app, uiServer, "/JobViewServer", "org.kde.kuiserver", "requiresJobTracker", [], "").values, [false]);
    }

    function test_outside_the_rekta_session_it_owns_neither_name() {
        views.destroy();
        tryVerify(() => counterpart.nameOwner(server) === "" && counterpart.nameOwner(uiServer) === "");
        for (const sessionDesktop of ["", "KDE"]) {
            createTemporaryObject(viewsComponent, testCase, { sessionDesktop });
            wait(0);
            compare(counterpart.nameOwner(server), "", sessionDesktop);
            compare(counterpart.nameOwner(uiServer), "", sessionDesktop);
        }
    }

    function test_each_view_gets_a_path_of_its_own_below_the_server() {
        const first = requestView();
        const second = requestView();
        verify(first.startsWith("/JobViewServer/"), first);
        verify(first !== second);
    }

    function test_a_job_arrives_with_its_title_and_what_moves_where_and_shows_one_toast() {
        const { job, row } = copying(3, { totalFiles: 10, processedFiles: 3, destUrl: "file:///data/Downloads" });
        compare(row.summary, "Kopieren");
        compare(row.body, "3 von 10 dateien nach Downloads");
        compare(job.status, "info");
        compare(job.statusWord, "aktiv");
        compare(job.progress, 0.4);
        verify(toaster.open !== null, "it shows once as a toast");
        compare(toaster.open.title, "Kopieren");
        compare(toaster.open.status, "");
    }

    function test_a_single_file_names_itself_and_where_it_goes() {
        const { row } = copying(3, { totalFiles: 1, descriptionValue1: "/data/bild%20gross.iso", descriptionValue2: "file:///media/stick", destUrl: "file:///media/stick/" });
        compare(row.body, "bild gross.iso nach stick");
    }

    function test_without_a_percent_the_share_follows_the_bytes_also_past_four_gigabytes_and_else_stays_unknown() {
        const path = requestView(3);
        update(path, { title: "Kopieren" });
        tryVerify(() => board.rows.length === 1);
        compare(board.rows[0].notification.progress, -1, "unknown");
        views.interval = 10;
        update(path, { totalBytes: 6e9, processedBytes: 1.5e9 });
        tryCompare(board.rows[0].notification, "progress", 0.25);
    }

    function test_a_job_without_a_word_yet_and_ending_at_once_never_shows() {
        const path = requestView(3);
        terminate(path, 0, "");
        wait(50);
        compare(board.rows.length, 0);
        compare(toaster.open, null);
        compare(Object.keys(views.jobs), [], "and it is forgotten");
    }

    function test_pause_resume_and_cancel_reach_the_program_at_its_job_path() {
        const { path, row } = copying(3);
        const heard = [];
        app.received.connect((sender, at, iface, member) => heard.push(`${at} ${member}`));
        for (const member of ["suspendRequested", "resumeRequested", "cancelRequested"])
            verify(app.listen(view, member, server, path));
        callFrom(app, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetId", [], "");
        compare(board.actionsOf(row).map(action => action.text), ["pausieren", "abbrechen"]);
        board.invokeAction(row, "suspend");
        board.invokeAction(row, "cancel");
        tryCompare(heard, "length", 2);
        compare(heard, [`${path} suspendRequested`, `${path} cancelRequested`]);
        views.interval = 10;
        update(path, { suspended: true });
        tryCompare(row.notification, "statusWord", "pausiert");
        compare(row.notification.status, "warning");
        compare(board.actionsOf(row).map(action => action.text), ["fortsetzen", "abbrechen"]);
        board.invokeAction(row, "resume");
        tryCompare(heard, "length", 3);
        compare(heard[2], `${path} resumeRequested`);
    }

    function test_a_job_offers_only_the_verbs_its_program_allows() {
        const killable = copying(1).row;
        compare(board.actionsOf(killable).map(action => action.text), ["abbrechen"]);
        update(requestView(2), { title: "Hochladen" });
        tryVerify(() => board.rows.length === 2);
        compare(board.actionsOf(board.rows[0]).map(action => action.text), ["pausieren"]);
    }

    function test_a_cancel_by_the_person_takes_the_row_away_without_a_word() {
        const { path } = copying(3);
        terminate(path, 1, "Der Vorgang wurde abgebrochen.");
        tryVerify(() => board.rows.length === 0);
    }

    function test_a_finished_job_says_fertig_without_bar_verbs_or_toast_of_its_own() {
        const { path, job, row } = copying(3);
        const arrival = toaster.open;
        terminate(path, 0, "");
        tryCompare(job, "statusWord", "fertig");
        compare(job.status, "success");
        verify(!job.running, "no bar");
        compare(board.actionsOf(row), []);
        verify(toaster.open === arrival, "no toast of its own");
        compare(board.rows.length, 1, "the row stays");
    }

    function test_a_failed_job_says_why_in_its_row_and_in_a_toast_with_the_error_fill() {
        const { path, job, row } = copying(3);
        terminate(path, 111, "Auf dem Ziel ist kein Platz mehr.");
        tryCompare(job, "statusWord", "fehlgeschlagen");
        compare(job.status, "error");
        compare(row.body, "Auf dem Ziel ist kein Platz mehr.");
        tryVerify(() => toaster.open?.status === "error");
        compare(toaster.open.title, "Kopieren");
        compare(toaster.open.text, "Auf dem Ziel ist kein Platz mehr.");
        verify(board.showing === row, "the failure toast is the job's");
    }

    function test_a_job_begins_and_ends_well_without_a_sound_and_its_failure_sounds_once_as_a_refusal_data() {
        return [
            { tag: "calm", situation: "", toasts: true, heard: ["dialog-error"] },
            { tag: "do not disturb", situation: "doNotDisturb", toasts: false, heard: ["dialog-error"] },
            { tag: "full screen", situation: "fullScreen", toasts: false, heard: ["dialog-error"] },
            { tag: "call", situation: "inCall", toasts: true, heard: ["dialog-error-quiet"] },
            { tag: "locked", situation: "locked", toasts: true, heard: [] },
            { tag: "switched off", situation: "on", value: false, toasts: true, heard: [] }
        ];
    }

    function test_a_job_begins_and_ends_well_without_a_sound_and_its_failure_sounds_once_as_a_refusal(data) {
        const sounds = createTemporaryObject(soundsComponent, testCase);
        if (data.situation)
            sounds[data.situation] = data.value ?? true;
        board.quiet = !data.toasts;
        const { path, job } = copying(3);
        const fine = requestView(3);
        update(fine, { title: "Kopieren" });
        tryVerify(() => board.rows.length === 2);
        const doneJob = board.rows[0].notification;
        terminate(fine, 0, "");
        tryCompare(doneJob, "status", "success");
        compare(sounds.heard, [], "neither the start nor a good end");
        terminate(path, 111, "Auf dem Ziel ist kein Platz mehr.");
        tryCompare(job, "status", "error");
        compare(sounds.heard, data.heard);
        compare(toaster.open?.status === "error", data.toasts, "the toast stays held back as before");
    }

    function test_a_job_taken_out_of_the_list_fails_without_a_sound() {
        const failed = createTemporaryObject(spyComponent, testCase, { target: board, signalName: "workFailed" });
        const { path, job, row } = copying(3);
        board.remove([row]);
        terminate(path, 111, "Auf dem Ziel ist kein Platz mehr.");
        tryCompare(job, "status", "error");
        compare(failed.count, 0);
    }

    function test_a_failure_while_toasts_are_silenced_waits_unseen_in_the_list() {
        board.quiet = true;
        const { path, job, row } = copying(3);
        board.seen();
        verify(!row.unseen);
        terminate(path, 111, "Auf dem Ziel ist kein Platz mehr.");
        tryCompare(job, "status", "error");
        compare(toaster.open, null, "no failure toast");
        verify(row.unseen);
    }

    function test_a_job_whose_program_leaves_the_bus_fails_with_the_reason() {
        const { job } = copying(3);
        app.destroy();
        tryCompare(job, "status", "error", 5000);
        compare(job.body, "Die App wurde unerwartet beendet.");
    }

    function test_the_arrival_toast_of_a_job_carries_no_action_so_a_press_cannot_end_the_work() {
        for (const [index, capabilities] of [1, 2, 3].entries()) {
            update(requestView(capabilities), { title: "Kopieren" });
            tryVerify(() => board.rows.length === index + 1);
            verify(toaster.open !== null, `capabilities ${capabilities}: it shows`);
            verify(!toaster.open.act, `capabilities ${capabilities}: no action on its toast`);
            verify(board.actionsOf(board.rows[0]).length > 0, `capabilities ${capabilities}: its row keeps the verbs`);
        }
    }

    function test_a_job_arriving_while_quiet_shows_no_toast_and_waits_unseen() {
        board.quiet = true;
        const { row } = copying(3);
        compare(toaster.open, null);
        verify(row.unseen);
    }

    function test_a_removed_running_job_comes_back_with_undo_although_it_moved_on() {
        const { path, row } = copying(3);
        views.interval = 10;
        board.remove([row]);
        compare(board.rows.length, 0);
        update(path, { percent: 60 });
        update(path, { percent: 70 });
        board.restore();
        compare(board.rows.length, 1);
        tryCompare(board.rows[0].notification, "progress", 0.7);
    }

    function test_a_job_taken_away_for_good_is_forgotten_and_its_updates_go_nowhere() {
        const { path, row } = copying(3);
        row.notification.dismiss();
        tryVerify(() => board.rows.length === 0);
        compare(Object.keys(views.jobs), [], "forgotten");
        update(path, { percent: 90 });
        compare(board.rows.length, 0);
    }

    function test_only_the_program_that_asked_for_the_view_may_change_it() {
        const { path, job } = copying(3);
        const stranger = createTemporaryObject(connectionComponent, testCase);
        views.interval = 10;
        update(path, { title: "Löschen", percent: 99 }, stranger);
        wait(50);
        compare(job.summary, "Kopieren");
        compare(job.progress, 0.4);
    }

    function test_a_press_on_a_job_brings_its_app_forward_and_the_row_stays() {
        const { row } = copying(3);
        const wanted = createTemporaryObject(spyComponent, testCase, { target: board, signalName: "appWanted" });
        board.press(row);
        compare(wanted.count, 1);
        compare(wanted.signalArguments[0][0], "org.kde.dolphin");
        compare(board.rows.length, 1);
        verify(row.notification !== null, "still a running job");
    }

    function test_a_passing_job_that_has_done_its_work_leaves_without_a_word() {
        const path = requestView(3, { transient: true });
        update(path, { title: "Vorschau laden", percent: 10 });
        tryVerify(() => board.rows.length === 1);
        terminate(path, 0, "");
        tryVerify(() => board.rows.length === 0);
    }

    function test_a_job_that_fails_before_it_told_anything_still_says_why() {
        const path = requestView(3);
        terminate(path, 111, "Das Ziel ist schreibgeschützt.");
        tryVerify(() => board.rows.length === 1);
        compare(board.rows[0].notification.status, "error");
        compare(board.rows[0].summary, "Das Ziel ist schreibgeschützt.", "without a title its reason is its one sentence");
    }

    // The bar's title has the same throttle (Throttled): the first change after quiet at once, then the newest once a second.
    function test_many_updates_in_a_second_land_once_and_as_the_newest() {
        const { path, job } = copying(3);
        const landed = createTemporaryObject(spyComponent, testCase, { target: job, signalName: "progressed" });
        for (const percent of [50, 60, 70])
            update(path, { percent });
        compare(job.progress, 0.4, "held back within the second");
        compare(landed.count, 0);
        tryCompare(landed, "count", 1, 1500);
        compare(job.progress, 0.7, "the newest");
    }

    function test_the_first_change_after_a_quiet_second_lands_at_once() {
        const { path, job } = copying(3);
        tryVerify(() => !views.hold.running, views.interval * 2, "nothing waits, so nothing ticks");
        update(path, { percent: 55 });
        compare(job.progress, 0.55);
    }

    function test_a_change_right_after_the_trailing_one_still_lands() {
        const { path, job } = copying(3);
        update(path, { percent: 50 });
        tryCompare(job, "progress", 0.5, 1500);
        update(path, { percent: 65 });
        compare(job.progress, 0.5, "it waits for the next second");
        tryCompare(job, "progress", 0.65, 1500);
    }

    function test_an_end_lands_at_once_with_what_still_waited() {
        const { path, job } = copying(3);
        update(path, { percent: 90 });
        terminate(path, 0, "");
        compare(job.progress, 0.9);
        compare(job.statusWord, "fertig");
    }

    function test_a_removed_job_that_failed_meanwhile_comes_back_saying_why() {
        const { path, row } = copying(3, { totalFiles: 10, processedFiles: 3, destUrl: "file:///data/Downloads" });
        board.remove([row]);
        terminate(path, 111, "Auf dem Ziel ist kein Platz mehr.");
        board.restore();
        compare(board.rows.length, 1);
        compare(board.rows[0].notification.statusWord, "fehlgeschlagen");
        compare(board.rows[0].body, "Auf dem Ziel ist kein Platz mehr.");
    }

    function test_a_removed_job_whose_words_changed_meanwhile_comes_back_with_the_new_ones() {
        const { path, row } = copying(3);
        views.interval = 10;
        board.remove([row]);
        update(path, { infoMessage: "Verzeichnis wird angelegt" });
        tryVerify(() => !views.hold.running);
        board.restore();
        compare(board.rows[0].body, "Verzeichnis wird angelegt");
    }

    function test_a_removed_job_that_fails_stays_quiet_without_a_toast_of_its_own() {
        const { path, row } = copying(3);
        board.remove([row]);
        terminate(path, 111, "Auf dem Ziel ist kein Platz mehr.");
        compare(toaster.open.text, "meldung entfernt", "the undo toast stands");
        verify(toaster.open.status !== "error", "no failure toast");
        compare(board.rows.length, 0);
    }

    function test_when_one_program_leaves_the_jobs_of_another_go_on() {
        const other = createTemporaryObject(connectionComponent, testCase);
        const mine = copying(3);
        const path = requestView(3, {}, other);
        update(path, { title: "Verschieben", percent: 5 }, other);
        tryVerify(() => board.rows.length === 2);
        const theirs = board.rows[0].notification;
        app.destroy();
        tryCompare(mine.job, "status", "error", 5000);
        compare(theirs.status, "info", "the program that stayed keeps its job");
    }

    function test_when_the_other_program_leaves_the_job_of_the_first_goes_on() {
        const other = createTemporaryObject(connectionComponent, testCase);
        const mine = copying(3);
        update(requestView(3, {}, other), { title: "Verschieben", percent: 5 }, other);
        tryVerify(() => board.rows.length === 2);
        const theirs = board.rows[0].notification;
        other.destroy();
        tryCompare(theirs, "status", "error", 5000);
        compare(mine.job.status, "info", "the program that stayed keeps its job");
    }

    function test_a_title_of_the_wrong_type_leaves_the_title_as_it_was() {
        const { path, job } = copying(3);
        views.interval = 10;
        update(path, { title: 5, percent: 50 });
        tryCompare(job, "progress", 0.5);
        compare(job.summary, "Kopieren");
    }

    function test_a_job_that_ends_twice_sounds_once() {
        const sounds = createTemporaryObject(soundsComponent, testCase);
        let now = 0;
        sounds.clock = () => now;
        const { path } = copying(3);
        terminate(path, 111, "Auf dem Ziel ist kein Platz mehr.");
        now = 5000;
        terminate(path, 111, "Auf dem Ziel ist kein Platz mehr.");
        compare(sounds.heard, ["dialog-error"]);
    }
}
