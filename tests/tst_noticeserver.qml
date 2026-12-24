pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import DBusCounterpart
import Notices
import Rekta
import RektaShell.DBus
import RektaShell.Notices
import "../shell/services"

TestCase {
    id: testCase

    name: "NoticeServer"
    visible: true
    when: windowShown
    width: 600
    height: 400

    readonly property string service: "org.freedesktop.Notifications"
    readonly property string path: "/org/freedesktop/Notifications"
    // The wall clock the toasts run against, in ms.
    property double time: 0
    // What the compositor would grant.
    property string token: "token-1"
    // Whether the shell has read the desktop entries, which name the chat's program.
    property bool entriesRead: true
    property Item shell
    property NoticeKeeper keeper
    property NoticeServer server
    property NoticeBoard board
    property Toaster toaster
    // The program that notifies, on a connection of its own, and what it heard: [member, …arguments].
    property DBusConnection app
    property var heard: []

    Counterpart {
        id: counterpart
    }

    FileFixture {
        id: files
    }

    // The shell's parts as Notifications.qml joins them.
    Component {
        id: shellComponent

        Item {
            id: scene

            property string sessionDesktop: "rekta"
            property string sessionId: "3"
            property int most: 1000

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
                most: scene.most
                iconUrl: name => `image://icon/${name}`
                senderOf: (desktopEntry, appName) => testCase.entriesRead && desktopEntry === "org.example.chat" ? "Chat" : appName
            }

            NoticeServer {
                id: noticeServer

                objectName: "server"
                version: "1.2.3"
                most: scene.most
                askToken: done => Qt.callLater(() => done(testCase.token))
                iconOf: desktopEntry => desktopEntry === "org.example.chat" ? "chat-icon" : ""
                folder: NoticeFolder {
                    path: files.path("notices")
                }
                onArrived: notice => noticeBoard.arrive(notice)
            }

            NoticeKeeper {
                objectName: "keeper"
                sessionDesktop: scene.sessionDesktop
                sessionId: scene.sessionId
                board: noticeBoard
                server: noticeServer
                Component.onCompleted: start()
            }
        }
    }

    Component {
        id: connectionComponent

        DBusConnection {
            onReceived: (sender, path, iface, member, args) => testCase.heard.push([member, ...args])
        }
    }

    Component {
        id: jobComponent

        JobNotice {
            desktopEntry: "org.example.files"
            appName: "files"
            summary: "copying"
        }
    }

    Component {
        id: imageComponent

        Image {
            smooth: false
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        time = 0;
        token = "token-1";
        entriesRead = true;
        heard = [];
        files.remove("notices");
        startShell({});
        app = createTemporaryObject(connectionComponent, testCase);
        for (const member of ["NotificationClosed", "ActionInvoked", "ActivationToken"])
            app.listen(service, member, "", path);
        // The bus has the subscriptions once a call on the same connection is answered.
        settle();
    }

    function cleanup() {
        stopShell();
    }

    function startShell(properties) {
        shell = shellComponent.createObject(testCase, properties) as Item;
        keeper = findChild(shell, "keeper");
        server = findChild(shell, "server");
        board = findChild(shell, "board");
        toaster = findChild(shell, "toaster");
    }

    // The keeper writes a tenth of a second after the first change.
    function letKeep() {
        tryVerify(() => !keeper.hold.running);
    }

    function stopShell() {
        if (!shell)
            return;
        letKeep();
        shell.destroy();
        shell = null;
        tryVerify(() => counterpart.nameOwner(service) === "");
    }

    function restartShell(properties) {
        stopShell();
        startShell(properties ?? {});
    }

    function call(member, args, signature) {
        let answer = null;
        app.call(service, path, service, member, args, signature, (error, values) => answer = { error, values });
        tryVerify(() => answer !== null);
        compare(answer.error, null);
        return answer.values;
    }

    // Whatever the server sent before has arrived once it answers.
    function settle() {
        call("GetCapabilities", [], "");
    }

    // Sends a notification and answers its number.
    function notify(properties) {
        const sent = Object.assign({ appName: "chat", replaces: 0, icon: "", summary: "anna", body: "lunch at noon?", actions: [], hints: {}, timeout: -1 }, properties);
        return call("Notify", [sent.appName, sent.replaces, sent.icon, sent.summary, sent.body, sent.actions, sent.hints, sent.timeout], "susssasa{sv}i")[0];
    }

    function close(number) {
        call("CloseNotification", [number], "u");
    }

    // A toast waits for the one before to go; its time runs from then on.
    function letToastRunOut() {
        tryVerify(() => toaster.open.running);
        time += 60000;
        toaster.open.step();
        tryVerify(() => toaster.open === null);
    }

    function pictures() {
        return files.names("notices").filter(name => name.endsWith(".png"));
    }

    function keptText() {
        return files.text(`file://${files.path("notices/notices.json")}`);
    }

    // The pixels of a grey picture as the hint has them, each row `stride` bytes.
    function pixels(width, height, stride) {
        return [width, height, stride, false, 8, 3, new Uint8Array(stride * height).fill(200).buffer];
    }

    function longText(length) {
        return "x".repeat(length);
    }

    function test_it_tells_what_it_can_do_and_who_it_is() {
        compare(call("GetCapabilities", [], "")[0], ["body", "actions", "icon-static"]);
        compare(call("GetServerInformation", [], ""), ["rekta-shell", "Rekta", "1.2.3", "1.2"]);
    }

    function test_outside_the_rekta_session_it_neither_serves_nor_keeps_anything() {
        stopShell();
        files.remove("notices");
        startShell({ sessionDesktop: "KDE" });
        board.seen();
        wait(200);
        compare(counterpart.nameOwner(service), "");
        verify(!files.names(".").includes("notices"));
    }

    function test_a_notification_arrives_with_all_its_program_says() {
        const number = notify({
            hints: { "desktop-entry": "org.example.chat", urgency: 2, resident: true, "sound-name": "bell", "suppress-sound": false },
            actions: ["default", "open", "reply", "reply"],
            timeout: 0
        });
        const notice = board.rows[0].notification;
        compare(notice.number, number);
        compare([notice.appName, notice.summary, notice.body], ["chat", "anna", "lunch at noon?"]);
        compare([notice.desktopEntry, notice.appIcon], ["org.example.chat", "chat-icon"], "without an icon of its own it has its app's");
        compare([notice.urgency, notice.resident, notice.fleeting, notice.expireTimeout], [NoticeBoard.Critical, true, false, 0]);
        compare([notice.hints["sound-name"], notice.hints["suppress-sound"]], ["bell", false]);
        compare(notice.actions.map(action => [action.identifier, action.text]), [["default", "open"], ["reply", "reply"]]);
        compare(toaster.open.title, "anna");
        notify({ icon: "own", hints: { "desktop-entry": "org.example.chat" } });
        compare(board.rows[0].notification.appIcon, "own");
    }

    function test_an_urgency_that_does_not_exist_is_normal_and_a_flag_may_be_a_number() {
        notify({ hints: { urgency: 7, transient: 1 } });
        const notice = Object.values(server.open)[0];
        compare(notice.urgency, NoticeBoard.Normal);
        verify(notice.fleeting);
        compare(board.rows.length, 0, "a transient one stays out of the list");
    }

    function test_a_replacement_changes_the_same_notification_and_its_row() {
        const number = notify({ actions: ["a", "one"] });
        compare(notify({ replaces: number, summary: "ben", body: "later", icon: "other", actions: ["b", "two"] }), number);
        compare(board.rows.length, 1);
        compare([board.rows[0].summary, board.rows[0].body, board.rows[0].icon], ["ben", "later", "image://icon/other"]);
        compare(board.actionsOf(board.rows[0]), [{ identifier: "b", text: "two" }]);
        compare(toaster.open.title, "ben");
        compare(heard, []);
    }

    function test_a_replacement_of_the_picture_alone_reaches_the_row() {
        const number = notify({ icon: "before" });
        notify({ icon: "after", replaces: number });
        compare(board.rows[0].icon, "image://icon/after");
    }

    function test_replacing_one_that_has_gone_is_a_new_notification() {
        const number = notify({});
        close(number);
        const next = notify({ replaces: number });
        verify(next !== number);
        compare(board.rows.map(row => row.notification.number), [next]);
    }

    function test_its_program_learns_why_a_notification_closed_and_only_once() {
        const ranOut = notify({});
        letToastRunOut();
        const removed = notify({});
        board.rows[0].notification.dismiss();
        const closed = notify({});
        close(closed);
        close(closed);
        close(12345);
        settle();
        compare(heard, [["NotificationClosed", ranOut, 1], ["NotificationClosed", removed, 2], ["NotificationClosed", closed, 3]]);
        compare(Object.keys(server.open), []);
    }

    function test_one_nobody_sees_closes_after_its_program_has_its_number() {
        const order = [];
        app.received.connect((sender, path, iface, member, args) => order.push(`${member} ${args[0]}`));
        app.call(service, path, service, "Notify", ["chat", 0, "", "low", "", [], { urgency: 0, transient: true }, -1], "susssasa{sv}i", (error, values) => order.push(`number ${values[0]}`));
        tryVerify(() => order.length === 2);
        compare(order, ["number 1", "NotificationClosed 1"]);
    }

    function test_an_action_brings_the_token_before_the_action_and_then_the_end() {
        const number = notify({ actions: ["default", "open"] });
        toaster.open.pressText();
        compare(board.rows.length, 0, "it goes at once");
        tryVerify(() => heard.length === 3);
        compare(heard, [["ActivationToken", number, "token-1"], ["ActionInvoked", number, "default"], ["NotificationClosed", number, 2]]);
    }

    function test_an_action_of_a_resident_one_leaves_it_open() {
        const number = notify({ actions: ["next", "next"], hints: { resident: true } });
        board.invokeAction(board.rows[0], "next");
        tryVerify(() => heard.length === 2);
        settle();
        compare(heard, [["ActivationToken", number, "token-1"], ["ActionInvoked", number, "next"]]);
        compare(board.rows.length, 1);
    }

    function test_without_a_token_the_action_still_reaches_the_program() {
        token = "";
        const number = notify({ actions: ["default", "open"] });
        board.press(board.rows[0]);
        tryVerify(() => heard.length === 2);
        compare(heard, [["ActionInvoked", number, "default"], ["NotificationClosed", number, 2]]);
    }

    function test_where_no_compositor_grants_a_token_asking_calls_back_with_none() {
        const granted = [];
        ActivationTokens.ask(given => granted.push(given));
        tryVerify(() => granted.length === 1);
        compare(granted, [""]);
    }

    function test_long_words_are_cut_and_never_inside_a_character() {
        notify({ appName: longText(1000), summary: longText(499) + "\u{1F600}", body: longText(100000), actions: ["a", longText(1000)] });
        const notice = board.rows[0].notification;
        compare(notice.appName.length, 200);
        compare(notice.summary, longText(499));
        compare(notice.body.length, 5000);
        compare(notice.actions[0].text.length, 100);
    }

    function test_a_name_or_path_that_is_too_long_is_left_out_as_cut_it_would_name_another() {
        const long = longText(4097);
        notify({ icon: `/${long}`, actions: [long, "a", "b", "b"], hints: { "desktop-entry": long, "image-path": `/${long}`, "sound-file": long, "sound-name": longText(4096) } });
        const notice = board.rows[0].notification;
        compare([notice.appIcon, notice.desktopEntry, notice.image], ["", "", ""]);
        compare(notice.actions.map(action => action.identifier), ["b"]);
        compare(Object.keys(notice.hints), ["sound-name"]);
    }

    function test_only_so_many_actions_and_plain_hints_are_kept() {
        const hints = { a_list: [1, 2], a_map: { a: 1 } };
        for (let i = 0; i < 80; i++)
            hints[`h${i}`] = i;
        notify({ actions: Array.from({ length: 100 }, (_, i) => `a${i}`), hints });
        const notice = board.rows[0].notification;
        compare(notice.actions.length, 20);
        compare(Object.keys(notice.hints).length, 50);
        verify(!("a_list" in notice.hints) && !("a_map" in notice.hints));
    }

    function test_actions_that_do_not_pair_up_are_none() {
        notify({ actions: ["a", "one", "b"] });
        compare(board.rows[0].notification.actions, []);
    }

    function test_beyond_the_most_the_oldest_is_dismissed_and_its_program_told() {
        stopShell();
        startShell({ most: 3 });
        const numbers = [1, 2, 3, 4].map(summary => notify({ summary: `${summary}` }));
        settle();
        compare(board.rows.map(row => row.summary), ["4", "3", "2"]);
        compare(heard, [["NotificationClosed", numbers[0], 2]]);
    }

    function test_beyond_the_most_one_without_a_row_goes_as_well() {
        stopShell();
        startShell({ most: 3 });
        const warn = () => notify({ actions: ["1", "open"], hints: { "x-kde-appname": "freespacenotifier", "x-kde-eventId": "freespacenotif" } });
        const numbers = [1, 2, 3, 4].map(warn);
        settle();
        compare(Object.keys(server.open).map(Number), numbers.slice(1));
        compare(heard, [["NotificationClosed", numbers[0], 2]]);
    }

    function test_rows_that_ran_out_count_towards_the_most_as_well() {
        stopShell();
        startShell({ most: 2 });
        for (const summary of ["1", "2", "3"]) {
            notify({ summary });
            letToastRunOut();
        }
        compare(board.rows.map(row => row.summary), ["3", "2"]);
    }

    function test_a_picture_sent_as_pixels_is_kept_small_in_a_folder_of_the_user_alone() {
        notify({ icon: "chat-icon", hints: { "image-data": pixels(300, 200, 904) } });
        const icon = board.rows[0].icon;
        verify(icon.startsWith(`file://${files.path("notices")}/`), icon);
        compare(files.mode("notices"), "700");
        compare(files.mode(`notices/${pictures()[0]}`), "600");
        const image = createTemporaryObject(imageComponent, testCase, { source: icon });
        tryCompare(image, "status", Image.Ready);
        compare([image.implicitWidth, image.implicitHeight], [192, 128]);
    }

    function test_a_small_picture_keeps_its_size_and_pixels() {
        // Rows of 8 bytes: two pixels and two bytes of padding, which the last row leaves out.
        const bytes = [255, 0, 0, 0, 255, 0, 0, 0, 0, 0, 255, 9, 9, 9];
        notify({ hints: { icon_data: [2, 2, 8, false, 8, 3, new Uint8Array(bytes).buffer] } });
        const image = createTemporaryObject(imageComponent, testCase, { source: board.rows[0].icon });
        tryCompare(image, "status", Image.Ready);
        compare([image.implicitWidth, image.implicitHeight], [2, 2]);
        const shot = grabImage(image);
        compare([shot.pixel(0, 0), shot.pixel(1, 0), shot.pixel(0, 1), shot.pixel(1, 1)].map(String), ["#ff0000", "#00ff00", "#0000ff", "#090909"]);
    }

    function test_a_picture_with_alpha_keeps_its_colours() {
        notify({ hints: { "image-data": [1, 1, 4, true, 8, 4, new Uint8Array([255, 0, 0, 255]).buffer] } });
        const image = createTemporaryObject(imageComponent, testCase, { source: board.rows[0].icon });
        tryCompare(image, "status", Image.Ready);
        compare(String(grabImage(image).pixel(0, 0)), "#ff0000");
    }

    function test_pixels_that_are_not_what_they_say_give_no_picture_data() {
        const but = (index, value) => pixels(10, 10, 30).map((part, i) => i === index ? value : part);
        return [
            { tag: "a byte short", data: but(6, new Uint8Array(299).buffer) },
            { tag: "rows too short", data: but(2, 29) },
            { tag: "rows of a negative length", data: but(2, -30) },
            { tag: "no width", data: but(0, 0) },
            { tag: "a negative height", data: but(1, -10) },
            { tag: "alpha without its channel", data: but(3, true) },
            { tag: "a channel for alpha it has not", data: but(5, 4) },
            { tag: "sixteen bits a sample", data: but(4, 16) },
            { tag: "wider than any picture", data: pixels(4097, 1, 12291) },
            { tag: "higher than any picture", data: pixels(1, 4097, 3) },
            { tag: "a list too short", data: [1, 1] },
            { tag: "no list", data: "text" }
        ];
    }

    function test_pixels_that_are_not_what_they_say_give_no_picture(data) {
        notify({ icon: "chat-icon", hints: { "image-data": data.data } });
        compare(board.rows[0].icon, "image://icon/chat-icon");
        compare(pictures(), []);
    }

    function test_a_picture_of_the_net_is_never_fetched() {
        for (const url of ["http://127.0.0.1:1/a.png", "https://example.com/a.png"]) {
            notify({ icon: url, hints: { "image-path": url } });
            compare(board.rows[0].icon, "", url);
        }
    }

    function test_markup_stays_the_text_it_is() {
        const body = "<b>bold</b> <img src='http://127.0.0.1:1/a.png'>";
        notify({ body });
        compare(board.rows[0].body, body);
    }

    function test_a_picture_goes_with_its_notification() {
        const number = notify({ hints: { "image-data": pixels(10, 10, 30) } });
        notify({ hints: { "image-data": pixels(10, 10, 30) } });
        compare(pictures().length, 2);
        close(number);
        tryVerify(() => pictures().length === 1);
        verify(board.rows[0].icon.endsWith(pictures()[0]));
    }

    function test_open_ones_outlive_a_restart_and_their_actions_still_reach_the_program() {
        const number = notify({
            actions: ["default", "open", "reply", "reply"],
            hints: { "desktop-entry": "org.example.chat", "image-data": pixels(10, 10, 30) },
            timeout: 0
        });
        letToastRunOut();
        const { icon, time: arrived } = board.rows[0];
        restartShell();
        settle();
        compare(heard, [], "its program hears nothing of the restart");
        compare(toaster.open, null, "it toasted before");
        compare(board.rows.length, 1);
        compare([board.rows[0].summary, board.rows[0].body, board.rows[0].sender, board.rows[0].icon], ["anna", "lunch at noon?", "Chat", icon]);
        compare(board.rows[0].time.getTime(), arrived.getTime());
        compare(board.unseen, 1, "nobody has seen it");
        compare(pictures().length, 1);
        board.press(board.rows[0]);
        tryVerify(() => heard.length === 3);
        compare(heard[1], ["ActionInvoked", number, "default"]);
    }

    function test_the_name_a_sender_had_holds_before_the_desktop_entries_are_read_again() {
        notify({ hints: { "desktop-entry": "org.example.chat" } });
        stopShell();
        entriesRead = false;
        startShell({});
        compare(board.rows[0].sender, "Chat");
    }

    function test_a_job_is_not_kept() {
        board.arrive(createTemporaryObject(jobComponent, testCase));
        compare(board.rows.length, 1);
        letKeep();
        verify(!keptText().includes("copying"));
        restartShell();
        compare(board.rows, []);
    }

    function test_a_seen_one_stays_seen_and_one_whose_toast_stood_is_unseen() {
        notify({ summary: "seen", timeout: 0 });
        letToastRunOut();
        letKeep();
        board.seen();
        restartShell();
        compare(board.unseen, 0);
        notify({ summary: "standing" });
        restartShell();
        compare(board.rows.map(row => [row.summary, row.unseen]), [["standing", true], ["seen", false]]);
    }

    function test_the_rows_of_those_that_ran_out_come_back_in_their_order() {
        notify({ summary: "first" });
        letToastRunOut();
        notify({ summary: "second", timeout: 0 });
        letToastRunOut();
        notify({ summary: "", body: "third" });
        letToastRunOut();
        settle();
        heard = [];
        restartShell();
        compare(board.rows.map(row => [row.summary, row.notification === null]), [["third", true], ["second", false], ["first", true]]);
        settle();
        compare(heard, [], "their programs heard of their end before");
        restartShell();
        compare(board.rows.map(row => row.summary), ["third", "second", "first"], "a second restart keeps them too");
    }

    function test_after_a_restart_no_number_is_given_twice() {
        const number = notify({});
        close(number);
        restartShell();
        compare(notify({}), number + 1);
    }

    function test_a_replacement_reaches_one_kept_over_a_restart() {
        const number = notify({});
        restartShell();
        compare(notify({ replaces: number, summary: "ben" }), number);
        compare(board.rows.map(row => row.summary), ["ben"]);
    }

    function test_one_removed_before_a_restart_stays_removed_and_its_program_hears_it() {
        const number = notify({});
        board.remove([board.rows[0]]);
        restartShell();
        settle();
        compare(board.rows, []);
        compare(heard, [["NotificationClosed", number, 2]]);
    }

    function test_a_transient_one_does_not_come_back() {
        const number = notify({ hints: { transient: true } });
        restartShell();
        settle();
        compare(board.rows, []);
        compare(heard, [["NotificationClosed", number, 1]]);
    }

    function test_the_notice_of_a_full_disk_still_stands_after_a_restart() {
        notify({ body: "disk almost full", actions: ["1", "open"], hints: { "x-kde-appname": "freespacenotifier", "x-kde-eventId": "freespacenotif" } });
        verify(board.storageFull);
        restartShell();
        verify(board.storageFull);
        compare(board.storageText, "disk almost full");
        board.cleanUp();
        tryVerify(() => heard.length === 3);
        compare(heard[1][0], "ActionInvoked");
    }

    function test_another_session_starts_without_them_and_clears_what_was_kept() {
        notify({ summary: "secret", hints: { "image-data": pixels(10, 10, 30) } });
        restartShell({ sessionId: "4" });
        compare(board.rows, []);
        compare(files.names("notices"), ["notices.json"]);
        verify(!keptText().includes("secret"));
        compare(files.mode("notices/notices.json"), "600");
    }

    function test_a_kept_file_that_cannot_be_read_is_as_none() {
        stopShell();
        files.write("notices/notices.json", "{\"sessionId\": \"3\", \"entr");
        startShell({});
        compare(board.rows, []);
        notify({});
        compare(board.rows.length, 1);
    }

    function test_what_has_gone_is_no_longer_kept() {
        const number = notify({ summary: "secret" });
        tryVerify(() => keptText().includes("secret"));
        close(number);
        tryVerify(() => !keptText().includes("secret"));
    }
}
