pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import DBusCounterpart
import Notices
import Panel
import Rekta
import "../shell/Rekta/Reveal.js" as Reveal
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide
import "RingCut.js" as RingCut

TestCase {
    id: testCase

    name: "Messages"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1000
    height: 720

    // A 32px app icon, a blue square (a file, as a program names its own).
    readonly property string picture: Qt.resolvedUrl("pictures/blue-32.png").toString()
    // A title and a text of three lines, both too long for a row.
    readonly property string longSummary: "invoice 2026-10 for the build minutes and the storage of every project"
    readonly property string longBody: "Your invoice for October is ready.\nIt lists every build minute and every gigabyte of storage you used.\nPay by the 15th."
    // The wall clock the toasts run against, in ms.
    property double time: 0
    // What the fake notifications were asked to do and told, oldest first.
    property alias calls: fakes.calls
    property Item scene
    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var side
    property var messages
    property var opener
    property NoticeBoard board
    property Toaster toaster
    property SignalSpy wanted

    // As the shell has it: "meldungen N" in the bar opens the panel on its facet, and a pressed row closes it.
    component ShellPanel: SidePanel {
        id: panel

        required property NoticeBoard board

        titles: ["steuerung", "meldungen"]

        Item {
            objectName: "controls"
        }

        Messages {
            objectName: "messages"
            board: panel.board
            onActed: panel.close()
        }
    }

    FakeNotifications {
        id: fakes
    }

    Component {
        id: sceneComponent

        Rectangle {
            width: 900
            height: 640
            color: Tokens.color.bg

            AppBarButton {
                objectName: "opener"
                x: Tokens.spaceL
                y: parent.height - height
                icon: "bell"
                text: "meldungen"
                count: noticeBoard.unseen
                onClicked: scenePanel.toggle(1)
            }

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
                quiet: true
            }

            ShellPanel {
                id: scenePanel

                objectName: "panel"
                anchors.fill: parent
                board: noticeBoard
            }
        }
    }

    Component {
        id: jobComponent

        JobNotice {}
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    readonly property easingCurve landing: ({ type: Easing.Bezier, bezierCurve: Tokens.easeLanding })
    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })

    // Two rows in a column whose gap closes when the first hides; the second moves up by `travel`, half faded.
    Component {
        id: roomComponent

        Column {
            property alias gone: first.visible
            readonly property alias second: next

            move: RowsMakeRoom {}

            Rectangle {
                id: first

                width: 50
                height: 100
            }

            Rectangle {
                id: next

                width: 50
                height: 50
                opacity: 0.2
            }
        }
    }

    // Rows 30 high in a column, as the lists have them: "first" and "last" stand, others come where they are inserted.
    Component {
        id: arrivalComponent

        Column {
            function insert(at: int, name: string) {
                names.insert(at, {
                    name: name
                });
            }

            add: RowArrival {}
            move: RowsMakeRoom {}

            Repeater {
                model: ListModel {
                    id: names

                    ListElement {
                        name: "first"
                    }
                    ListElement {
                        name: "last"
                    }
                }

                Rectangle {
                    required property string name

                    objectName: name
                    width: 50
                    height: 30
                }
            }
        }
    }

    function init() {
        KeyboardHand.leads = true;
        KeyboardHand.keyed = false;
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "off";
        time = 0;
        calls = [];
        scene = createTemporaryObject(sceneComponent, testCase);
        side = findChild(scene, "panel");
        messages = findChild(scene, "messages");
        opener = findChild(scene, "opener");
        board = findChild(scene, "board");
        toaster = findChild(scene, "toaster");
        wanted = createTemporaryObject(spyComponent, testCase, { target: board, signalName: "appWanted" });
        // Where the test before left the pointer resting, a row may come to lie and bring up its tip after tip-delay.
        mouseMove(scene, 1, 1);
    }

    function cleanup() {
        Tips.hide();
        Prefs.motion = "system";
        Prefs.theme = "system";
    }

    // A notification arrives as the server hands it over.
    function notify(properties, actions) {
        const fake = fakes.make(Object.assign({ body: "", image: testCase.picture }, properties), actions);
        board.arrive(fake);
        return fake;
    }

    // Three quietly collected notifications, the newest first: cleo, ben, anna.
    function three() {
        notify({ summary: "anna" }, [["default", "open"]]);
        notify({ summary: "ben" });
        notify({ summary: "cleo" });
    }

    // The rows in the list, from the top.
    function rows(): var {
        return Array.from(findChild(messages, "rows").children).filter(child => child instanceof MessageRow);
    }

    function summaries(): var {
        return rows().map(row => row.summary);
    }

    function openOnMessages() {
        side.show(1);
        tryVerify(() => !findChild(side, "passage").arriving, Tokens.durationModerate * 4, "it has come in");
        waitForRendering(scene);
    }

    function named(name: string): var {
        return findChild(messages, name);
    }

    // Pulls a row towards the trailing edge by a share of its width; `release` lets it go.
    function pull(row, share, release) {
        const y = row.height / 2;
        mousePress(row, 10, y);
        mouseMove(row, 30, y);
        mouseMove(row, 10 + share * row.width, y);
        if (release)
            mouseRelease(row, 10 + share * row.width, y);
    }

    // A job another program runs, told exactly as given, on the board.
    function jobOf(properties) {
        const made = createTemporaryObject(jobComponent, testCase, { appName: "Dolphin", capabilities: 3 });
        made.apply(properties);
        board.arrive(made);
        return made;
    }

    // A copy of 10 files to Downloads, 40 % done; `properties` change that.
    function job(properties) {
        return jobOf(Object.assign({ title: "Kopieren", totalFiles: 10, processedFiles: 3, destUrl: "file:///data/Downloads", percent: 40 }, properties ?? {}));
    }

    function test_out_of_sight_only_the_newest_have_rows_and_in_sight_all_do() {
        for (let i = 1; i <= 50; i++)
            notify({ summary: `mail ${i}` });
        wait(100);
        compare(rows().length, 20);
        compare(rows()[0].summary, "mail 50");
        openOnMessages();
        tryVerify(() => rows().length === 50);
        compare(rows()[49].summary, "mail 1");
        side.close();
        tryVerify(() => !messages.visible);
        wait(100);
        compare(rows().length, 20);
        compare(board.rows.length, 50);
    }

    function test_an_arrival_while_the_list_is_in_sight_keeps_every_row_and_its_focus_data() {
        return [20, 25, 60].map(count => ({ tag: `${count} rows`, count }));
    }

    function test_an_arrival_while_the_list_is_in_sight_keeps_every_row_and_its_focus(data) {
        for (let i = 1; i <= data.count; i++)
            notify({ summary: `mail ${i}` });
        openOnMessages();
        tryVerify(() => rows().length === data.count);
        const before = rows();
        before[data.count - 1].forceActiveFocus(Qt.TabFocusReason);
        notify({ summary: "new" });
        wait(100);
        compare(rows().length, data.count + 1);
        verify(before.every((row, k) => rows()[k + 1] === row), "every row is the one it was");
        verify(before[data.count - 1].activeFocus);
    }

    function test_a_scrolled_list_stands_where_it_stood_after_closing_and_opening_data() {
        return [{ tag: "at the end", share: 1 }, { tag: "half way", share: 0.5 }];
    }

    function test_a_scrolled_list_stands_where_it_stood_after_closing_and_opening(data) {
        for (let i = 1; i <= 60; i++)
            notify({ summary: `mail ${i}` });
        openOnMessages();
        tryVerify(() => rows().length === 60);
        waitForRendering(scene);
        const view = Reveal.scrollerOf(rows()[0]);
        const at = Math.round(data.share * (view.contentHeight - view.height));
        view.contentY = at;
        side.close();
        tryVerify(() => !messages.visible);
        wait(100);
        openOnMessages();
        compare(view.contentY, at);
    }

    function test_a_scroll_moves_each_row_as_a_whole() {
        for (let i = 0; i < 20; i++)
            job({ title: `Kopieren ${i}` });
        openOnMessages();
        const view = Reveal.scrollerOf(rows()[0]);
        Prefs.motion = "on";
        for (let i = 0; i < 50; i++) {
            view.elastic.answer(8, 8);
            view.elastic.step(4);
        }
        const [first, second] = rows();
        const shift = row => Array.from(row.transform).filter(part => part instanceof Translate).reduce((sum, part) => sum + part.y, 0);
        verify(shift(second) - shift(first) > 1, `${shift(first)} ${shift(second)}`);
        view.elastic.rest();
    }

    // The bands of the picture the panel comes in with, as they start to rise.
    function bandsAsItComes(): var {
        Prefs.motion = "on";
        side.show(1);
        return Array.from(findChild(side, "picture").children).filter(child => child.objectName === "band" && child.height > 0);
    }

    function test_as_the_panel_comes_in_its_rows_and_its_button_rise_one_after_the_other() {
        three();
        const bands = bandsAsItComes();
        compare(bands.length, 3, "the title before them");
        ["rows", "clear"].forEach((name, k) => {
            const top = named(name).mapToItem(side, 0, 0).y - Geometry.focusRingReach;
            fuzzyCompare(bands[k + 1].sourceRect.y, Math.max(findChild(side, "scroller").y, top), 1, name);
        });
    }

    function test_as_the_panel_comes_in_without_notifications_its_sentence_rises_after_the_title() {
        const bands = bandsAsItComes();
        compare(bands.length, 2);
        fuzzyCompare(bands[1].sourceRect.y, named("empty").mapToItem(side, 0, 0).y - Geometry.focusRingReach, 1);
    }

    function test_a_running_job_has_its_tag_and_its_bar_under_its_words_across_words_and_time() {
        job();
        openOnMessages();
        const row = rows()[0];
        const line = findChild(row, "stateLine");
        const body = findChild(row, "body");
        verify(line.visible);
        compare(findChild(line, "status").word, "aktiv");
        compare(findChild(line, "status").status, "info");
        const bar = findChild(line, "progress");
        verify(bar.visible);
        compare(bar.value, 0.4);
        compare(line.x, body.x, "it starts where the words start");
        compare(line.y, body.y + body.height, "right under the words");
        const time = findChild(row, "time");
        compare(line.x + line.width, time.x + time.width, "it ends where the time ends");
        compare(bar.x + bar.width, line.width, "the bar takes the rest");
        verify(bar.x >= findChild(line, "status").width + Tokens.spaceS);
        const offers = findChild(row, "offers");
        compare(offers.y, line.y + line.height, "its verbs follow");
        compare(row.implicitHeight, offers.y + offers.height + Tokens.spaceS);
        verify(row.Accessible.name.includes("aktiv"), row.Accessible.name);
    }

    function test_a_job_whose_share_is_unknown_runs_the_segment_along_its_bar() {
        jobOf({ title: "Herunterladen", destUrl: "file:///data/Downloads" });
        openOnMessages();
        const bar = findChild(rows()[0], "progress");
        verify(bar.visible);
        verify(findChild(bar, "busySegment").visible);
        verify(!findChild(bar, "fill").visible);
    }

    function test_a_paused_job_says_pausiert_in_the_waiting_colour() {
        const made = job();
        made.apply({ suspended: true });
        openOnMessages();
        const tag = findChild(rows()[0], "status");
        compare(tag.word, "pausiert");
        compare(tag.status, "warning");
    }

    function test_an_ended_job_keeps_its_tag_and_drops_its_bar_and_its_verbs() {
        const made = job();
        openOnMessages();
        made.end(0, "");
        tryCompare(findChild(rows()[0], "status"), "word", "fertig");
        compare(findChild(rows()[0], "status").status, "success");
        verify(!findChild(rows()[0], "progress").visible);
        verify(!findChild(rows()[0], "offers").visible);
    }

    function test_a_press_on_a_jobs_verb_steers_the_job_and_the_panel_stays_to_show_it() {
        const made = job();
        const asked = createTemporaryObject(spyComponent, testCase, { target: made, signalName: "requested" });
        openOnMessages();
        const [pause] = offers(rows()[0]);
        compare(pause.text, "pausieren");
        mouseClick(pause);
        compare(asked.signalArguments[0][0], "suspendRequested");
        compare(wanted.count, 0, "and the row is not pressed as well");
        verify(side.open, "the row shows what the program does next");
        made.apply({ suspended: true });
        compare(offers(rows()[0])[0].text, "fortsetzen");
    }

    function test_a_verb_with_the_focus_keeps_it_and_reads_the_new_word_as_the_job_pauses() {
        const made = job();
        openOnMessages();
        const row = rows()[0];
        for (const slot of [0, 1]) {
            const button = offers(row)[slot];
            button.forceActiveFocus(Qt.TabFocusReason);
            verify(button.activeFocus);
            made.apply({ suspended: slot === 0 });
            tryCompare(offers(row)[0], "text", slot === 0 ? "fortsetzen" : "pausieren");
            verify(offers(row)[slot] === button, "the same button");
            verify(button.activeFocus, "still has the focus");
        }
    }

    function test_when_a_jobs_verbs_end_the_focus_that_was_on_one_goes_to_its_row() {
        const made = job();
        openOnMessages();
        const row = rows()[0];
        offers(row)[1].forceActiveFocus(Qt.TabFocusReason);
        made.end(0, "");
        tryVerify(() => !findChild(row, "offers").visible);
        verify(row.activeFocus, "the row has it");
    }

    function test_a_focus_elsewhere_stays_where_it_is_when_a_jobs_verbs_end() {
        const made = job();
        openOnMessages();
        const row = rows()[0];
        const remove = findChild(row, "remove");
        remove.forceActiveFocus(Qt.TabFocusReason);
        made.end(0, "");
        tryVerify(() => !findChild(row, "offers").visible);
        verify(remove.activeFocus, "the remove button keeps it");
    }

    function test_a_job_that_can_only_be_cancelled_shows_one_verb_button() {
        const made = createTemporaryObject(jobComponent, testCase, { appName: "Dolphin", capabilities: 1 });
        made.apply({ title: "Kopieren" });
        board.arrive(made);
        openOnMessages();
        compare(offers(rows()[0]).map(button => button.text), ["abbrechen"]);
    }

    function test_a_notification_has_no_state_line() {
        notify({ summary: "Mia", body: "Can we move the call?" });
        openOnMessages();
        verify(!findChild(rows()[0], "stateLine").visible);
    }

    function test_a_row_names_its_sender_between_the_summary_and_the_time_and_the_screen_reader_hears_it_first() {
        notify({ appName: "Calendar", summary: "Book club at seven" });
        openOnMessages();
        const row = rows()[0];
        const sender = findChild(row, "sender");
        const summary = findChild(row, "summary");
        const time = findChild(row, "time");
        compare(sender.text, "Calendar");
        compare(sender.font.pixelSize, Tokens.fontSizeXxs);
        verify(!sender.truncated);
        compare(summary.x + summary.width + Tokens.spaceM, sender.x);
        verify(sender.x + sender.width < time.x, "the name stands before the time");
        compare(time.text, "gerade eben");
        compare(row.Accessible.name, "Calendar, Book club at seven, gerade eben");
    }

    function test_a_long_sender_beside_a_short_summary_leaves_the_summary_whole() {
        notify({ appName: "A calendar program with a very long name that goes on and on and on", summary: "Book club" });
        openOnMessages();
        const row = rows()[0];
        verify(findChild(row, "sender").truncated);
        verify(!findChild(row, "summary").truncated, "the summary needs less than half and keeps all of it");
        verify(findChild(row, "sender").width > findChild(row, "summary").width, "the name takes what the summary leaves");
    }

    function test_a_sender_on_one_line_whatever_it_holds_and_a_dot_only_beside_it() {
        notify({ appName: "Cal\nendar\nthird", summary: "Book club at seven" });
        notify({ appName: "", desktopEntry: "", summary: "No name" });
        openOnMessages();
        const [bare, named] = rows();
        compare(findChild(named, "sender").lineCount, 1);
        verify(findChild(named, "dot").visible);
        verify(!findChild(bare, "dot").visible, "no stray dot without a sender");
    }

    function test_a_row_without_a_sender_stands_as_it_did() {
        notify({ appName: "", desktopEntry: "org.example.unknown", summary: "Book club at seven" });
        openOnMessages();
        const row = rows()[0];
        verify(!findChild(row, "sender").visible);
        const summary = findChild(row, "summary");
        compare(summary.x + summary.width + Tokens.spaceM, findChild(row, "time").x);
        compare(row.Accessible.name, "Book club at seven, gerade eben");
    }

    function test_a_long_sender_and_a_long_summary_take_half_the_room_each_and_the_time_stays_whole() {
        notify({ appName: "A calendar program with a very long name that goes on and on and on", summary: testCase.longSummary });
        openOnMessages();
        const row = rows()[0];
        const sender = findChild(row, "sender");
        const summary = findChild(row, "summary");
        verify(sender.truncated, "the name ends in an ellipsis");
        verify(summary.truncated, "so does the summary");
        fuzzyCompare(sender.width, summary.width, 1, "each takes half of the room between them");
        compare(summary.x + summary.width + Tokens.spaceM, sender.x);
        compare(findChild(row, "time").text, "gerade eben");
        compare(findChild(row, "time").x + findChild(row, "time").width + Tokens.spaceM, findChild(row, "remove").x);
        verify(row.Accessible.name.startsWith("A calendar program with a very long name"), "all of it is read");
    }

    function test_the_list_stands_newest_first_with_icon_summary_time_and_one_line_of_body() {
        notify({ summary: "anna", body: "lunch at noon?" });
        notify({ summary: "invoice 2026-10", body: "Your invoice for October is ready. It lists every build minute and every gigabyte of storage you used." });
        openOnMessages();
        compare(summaries(), ["invoice 2026-10", "anna"]);
        const first = rows()[0];
        compare(findChild(first, "icon").source.toString(), testCase.picture);
        compare(findChild(first, "icon").width, Geometry.iconSize);
        compare(findChild(first, "summary").font.weight, Tokens.fontWeightSemibold);
        compare(findChild(first, "time").text, "gerade eben");
        compare(findChild(first, "time").font.features.tnum, 1, "tabular figures");
        const body = findChild(first, "body");
        compare(body.lineCount, 1, "one line of the body");
        verify(body.truncated, "cut");
        compare(findChild(first, "time").x + findChild(first, "time").width + Tokens.spaceM, findChild(first, "remove").x, "the time at the end, before the remove button");
    }

    function test_rows_stand_on_one_another_parted_by_space_s_above_and_below_alone() {
        three();
        openOnMessages();
        const list = rows();
        compare(list[1].y, list[0].y + list[0].height, "no line between");
        const words = findChild(list[1], "summary");
        compare(words.mapToItem(list[1], 0, 0).y, Tokens.spaceS);
    }

    function test_without_notifications_it_says_keine_meldungen_and_offers_nothing_to_remove() {
        openOnMessages();
        verify(named("empty").visible);
        compare(rows().length, 0);
        const empty = named("empty");
        compare(empty.children.length, 1, "the sentence alone, no line above it");
        compare(empty.children[0].y, Tokens.spaceM, "where the rows would start");
        compare(empty.implicitHeight, 2 * Tokens.spaceM + empty.children[0].height);
        verify(!named("rows").visible);
        verify(!named("clear").visible);
        verify(findChild(side, "pivot").activeFocus, "nothing to focus in the list");
    }

    // The words a screen reader reads as plain text in the facet, rows and their parts left out.
    function spokenTexts(item: var): var {
        return AccessibleNodes.under(item).filter(node => node.role === Accessible.StaticText).map(node => node.name);
    }

    function test_a_screen_reader_finds_keine_meldungen_only_without_rows() {
        openOnMessages();
        compare(spokenTexts(named("empty")), ["keine meldungen"]);
        notify({ summary: "anna" });
        waitForRendering(scene);
        compare(spokenTexts(named("empty")), []);
    }

    function test_the_bar_control_opens_the_panel_on_meldungen_and_that_sees_them_all() {
        three();
        compare(opener.words, "meldungen 3");
        mouseClick(opener);
        verify(side.open);
        compare(side.currentIndex, 1);
        compare(board.unseen, 0);
        compare(opener.words, "meldungen");
        compare(board.rows.length, 3, "seen, they stay");
        mouseClick(opener);
        tryVerify(() => !side.open, 1000, "pressed again, it closes");
    }

    function test_turning_to_meldungen_sees_them_too() {
        three();
        side.show(0);
        compare(board.unseen, 3);
        findChild(side, "pivot").select(1);
        compare(board.unseen, 0);
    }

    function test_what_comes_while_the_list_is_in_sight_is_seen_there_and_only_there() {
        openOnMessages();
        three();
        compare(board.unseen, 0);
        compare(opener.words, "meldungen");
        findChild(side, "pivot").select(0);
        notify({ summary: "dora" });
        compare(board.unseen, 1, "on the other facet it counts");
    }

    function test_focus_starts_at_the_newest_row_moves_through_the_rows_and_down_or_tab_after_the_last_reach_alle_entfernen() {
        three();
        openOnMessages();
        const list = rows();
        verify(list[0].activeFocus);
        keyClick(Qt.Key_Down);
        verify(list[1].activeFocus);
        keyClick(Qt.Key_End);
        verify(list[2].activeFocus);
        keyClick(Qt.Key_Down);
        verify(named("clear").activeFocus, "down from the last row, alle entfernen");
        keyClick(Qt.Key_Home);
        verify(list[0].activeFocus);
        keyClick(Qt.Key_End);
        keyClick(Qt.Key_Tab);
        verify(findChild(list[2], "remove").activeFocus, "the last row's remove button");
        keyClick(Qt.Key_Tab);
        verify(named("clear").activeFocus, "tab after the rows, alle entfernen");
        keyClick(Qt.Key_Escape);
        verify(!side.open, "Escape closes the panel");
    }

    function test_a_row_follows_the_pointer_pulled_towards_the_trailing_edge() {
        three();
        openOnMessages();
        const row = rows()[1];
        pull(row, 0.3, false);
        fuzzyCompare(findChild(row, "content").x, 0.3 * row.width, 1, "it follows");
        mouseMove(row, -40, row.height / 2);
        compare(findChild(row, "content").x, 0, "never towards the leading edge");
        mouseRelease(row, -40, row.height / 2);
    }

    function test_let_go_past_half_its_width_a_row_is_removed_and_short_of_it_it_stays_in_its_place() {
        three();
        openOnMessages();
        pull(rows()[1], 0.45, true);
        compare(summaries(), ["cleo", "ben", "anna"]);
        compare(findChild(rows()[1], "content").x, 0, "back in its place");
        compare(toaster.open, null, "nothing removed");
        pull(rows()[1], 0.55, true);
        compare(summaries(), ["cleo", "anna"]);
        compare(board.rows.map(row => row.summary), ["cleo", "anna"]);
        compare(toaster.open.text, "meldung entfernt");
        compare(calls, [], "it closes only once the undo window has run out");
    }

    function test_a_finger_pulling_a_row_past_half_the_panels_width_removes_the_row_and_leaves_the_panel_open() {
        three();
        openOnMessages();
        const row = rows()[1];
        const from = row.mapToItem(scene, 10, row.height / 2);
        const by = 0.6 * side.panelWidth;
        const touch = touchEvent(scene);
        touch.press(0, scene, from.x, from.y).commit();
        for (let step = 1; step <= 10; ++step)
            touch.move(0, scene, from.x + by * step / 10, from.y).commit();
        touch.release(0, scene, from.x + by, from.y).commit();
        compare(summaries(), ["cleo", "anna"], "the row's own swipe");
        verify(side.open, "the panel stays");
        compare(side.entry, 1);
    }

    function test_a_pulled_row_is_not_pressed() {
        three();
        openOnMessages();
        pull(rows()[2], 0.3, true);
        compare(calls, []);
        verify(side.open);
    }

    function test_the_entfernen_button_of_the_last_row_hands_the_focus_to_what_comes_before_the_list() {
        three();
        openOnMessages();
        const before = named("rows").nextItemInFocusChain(false);
        for (let left = 3; left > 0; --left) {
            const button = findChild(rows()[0], "remove");
            button.forceActiveFocus();
            button.clicked();
            tryCompare(rows(), "length", left - 1);
        }
        verify(before.activeFocus, "the stop Shift+Tab reaches from the list");
    }

    function test_delete_removes_the_focused_row_and_the_focus_goes_to_the_next() {
        three();
        openOnMessages();
        keyClick(Qt.Key_Delete);
        compare(summaries(), ["ben", "anna"]);
        verify(rows()[0].activeFocus, "ben");
        keyClick(Qt.Key_End);
        keyClick(Qt.Key_Delete);
        compare(summaries(), ["ben"]);
        verify(rows()[0].activeFocus, "the last gone, the one before");
        keyClick(Qt.Key_Delete);
        compare(summaries(), []);
        verify(findChild(side, "pivot").activeFocus, "none left, the pivot");
        compare(toaster.open.text, "3 meldungen entfernt");
    }

    function test_backspace_removes_the_focused_row_as_delete_does_but_not_with_ctrl() {
        three();
        openOnMessages();
        keyClick(Qt.Key_Backspace, Qt.ControlModifier);
        compare(summaries().length, 3);
        keyClick(Qt.Key_Backspace);
        compare(summaries(), ["ben", "anna"]);
        verify(rows()[0].activeFocus, "ben");
    }

    function test_undo_restores_the_row_in_its_place_and_dismiss_comes_only_once_the_window_has_run_out() {
        three();
        openOnMessages();
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Delete);
        compare(summaries(), ["cleo", "anna"]);
        time = toaster.undoWindow - 1;
        toaster.open.step();
        toaster.open.press();
        compare(summaries(), ["cleo", "ben", "anna"], "back in its place");
        compare(calls, []);
        keyClick(Qt.Key_Delete);
        compare(calls, [], "removed again");
        time += toaster.undoWindow - 1;
        toaster.open.step();
        compare(calls, []);
        time += 1;
        toaster.open.step();
        compare(calls, ["anna closed 2"], "the window has run out");
        compare(toaster.open, null);
    }

    function test_ctrl_z_in_the_panel_undoes_while_the_window_is_open() {
        three();
        openOnMessages();
        keyClick(Qt.Key_Delete);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(summaries(), ["cleo", "ben", "anna"]);
        verify(side.open);
    }

    function test_alle_entfernen_removes_them_all_and_undo_brings_them_all_back() {
        three();
        openOnMessages();
        mouseClick(named("clear"));
        compare(summaries(), []);
        verify(named("empty").visible);
        compare(toaster.open.text, "3 meldungen entfernt");
        toaster.open.press();
        compare(summaries(), ["cleo", "ben", "anna"]);
        mouseClick(named("clear"));
        time = toaster.undoWindow;
        toaster.open.step();
        compare(calls, ["cleo closed 2", "ben closed 2", "anna closed 2"]);
    }

    function test_alle_entfernen_stands_quiet_below_the_last_row_at_the_leading_edge_and_ends_the_list() {
        three();
        openOnMessages();
        const clear = named("clear");
        const list = named("rows");
        const at = clear.mapToItem(messages, 0, 0);
        compare(clear.text, "alle entfernen");
        compare(clear.variant, "quiet");
        compare(at.x, rows()[0].mapToItem(messages, 0, 0).x, "at the leading edge, where the rows begin");
        compare(at.y, list.mapToItem(messages, 0, 0).y + list.height + Tokens.spaceM, "space-m below the last row");
        compare(messages.height, at.y + clear.height + Tokens.spaceL, "nothing below it");
    }

    function test_alle_entfernen_keeps_its_focus_ring_whole_data() {
        return [{ tag: "compact" }, { tag: "comfortable" }];
    }

    function test_alle_entfernen_keeps_its_focus_ring_whole(data) {
        const density = Tokens.density;
        Tokens.density = data.tag;
        three();
        openOnMessages();
        named("clear").forceActiveFocus(Qt.TabFocusReason);
        const rings = RingCut.rings(named("clear")).length;
        const cut = RingCut.side(RingCut.cut(named("clear")));
        Tokens.density = density;
        verify(rings > 0, "a ring shows");
        compare(cut, "");
    }

    function test_pressed_from_the_keyboard_alle_entfernen_hands_the_focus_to_what_comes_before_the_list() {
        three();
        openOnMessages();
        keyClick(Qt.Key_End);
        keyClick(Qt.Key_Down);
        verify(named("clear").activeFocus);
        keyClick(Qt.Key_Return);
        compare(summaries(), []);
        verify(findChild(side, "pivot").activeFocus);
        compare(toaster.open.text, "3 meldungen entfernt");
    }

    // The first row arrived at the given date; the clock tells the given date.
    function tellTime(arrived: date, now: date): string {
        board.rows[0].time = arrived;
        board.rows = board.rows.slice();
        messages.clock = () => now;
        messages.renewNow();
        return findChild(rows()[0], "time").text;
    }

    function test_a_row_tells_how_long_ago_in_rektas_words() {
        notify({ summary: "anna" });
        openOnMessages();
        const arrived = new Date(2026, 9, 28, 10, 0, 20);
        compare(tellTime(arrived, new Date(2026, 9, 28, 10, 0, 50)), "gerade eben");
        compare(tellTime(arrived, new Date(2026, 9, 28, 10, 4, 30)), "vor 4 min");
        compare(tellTime(arrived, new Date(2026, 9, 28, 10, 59, 30)), "vor 59 min");
        compare(tellTime(arrived, new Date(2026, 9, 28, 12, 0, 30)), `um ${Calendar.timeWords(arrived, Qt.locale())}`);
        compare(tellTime(arrived, new Date(2026, 9, 29, 9, 0, 0)), `${Calendar.dateWords(arrived, Qt.locale())} um ${Calendar.timeWords(arrived, Qt.locale())}`);
        compare(tellTime(arrived, new Date(2026, 9, 28, 9, 0, 0)), "gerade eben", "a clock that runs behind does not count backwards");
    }

    function test_the_times_are_renewed_by_one_tick_a_minute_while_the_list_is_in_sight_and_by_none_otherwise() {
        notify({ summary: "anna" });
        const tick = named("tick");
        verify(!tick.running, "the panel is closed");
        openOnMessages();
        verify(tick.running && tick.repeat);
        compare(tick.interval, Calendar.untilNextMinute(messages.now), "it wakes when the minute changes");
        verify(tick.interval <= 60000);
        side.close();
        verify(!tick.running, "closed again");
    }

    function test_every_row_shows_its_time_and_then_its_remove_button_always_and_the_button_removes_with_undo() {
        three();
        openOnMessages();
        mouseMove(scene, 1, 1);
        findChild(side, "pivot").forceActiveFocus(Qt.TabFocusReason);
        const ben = rows()[1];
        const stillThere = what => {
            for (const row of rows()) {
                const remove = findChild(row, "remove");
                const time = findChild(row, "time");
                const summary = findChild(row, "summary");
                verify(remove.visible && time.visible, `${row.summary}, ${what}: the time and the remove button`);
                compare(remove.x + remove.width, row.width, "the button at the end of the summary's line");
                compare(remove.y + remove.height / 2, summary.y + summary.height / 2, "centred on it");
                compare(time.x + time.width + Tokens.spaceM, remove.x, "the time space-m before the button");
                const sender = findChild(row, "sender");
                compare(summary.x + summary.width + Tokens.spaceM, sender.visible ? sender.x : time.x, "the summary cut space-m before the name, or the time");
            }
        };
        stillThere("no pointer and no focus on it");
        mouseMove(ben, 40, 10);
        stillThere("the pointer on ben");
        ben.forceActiveFocus(Qt.TabFocusReason);
        stillThere("the focus on ben");
        const remove = findChild(ben, "remove");
        compare(remove.label, "entfernen");
        compare(remove.icon, "close");
        compare(remove.variant, "quiet");
        mouseClick(remove);
        compare(summaries(), ["cleo", "anna"]);
        compare(toaster.open.text, "meldung entfernt");
        compare(calls, [], "it closes only once the undo window has run out");
        toaster.open.press();
        compare(summaries(), ["cleo", "ben", "anna"], "undo brings it back");
    }

    function test_the_remove_button_shows_its_tip_entfernen_drawn_in_the_panel() {
        notify({ summary: "ben" });
        openOnMessages();
        const remove = findChild(rows()[0], "remove");
        keyClick(Qt.Key_Tab);
        verify(remove.activeFocus);
        const tip = findChild(side, "tip");
        verify(tip.visible, "the panel's window draws it");
        compare(findChild(tip, "words").text, "entfernen");
        const box = findChild(remove, "box");
        const at = box.mapToItem(tip.parent, 0, 0);
        verify(tip.x < at.x + box.width && tip.x + tip.width > at.x, "over its button");
        compare(tip.x, Math.round(tip.parent.width - Tokens.spaceM - tip.width), "space-m from the panel's trailing edge");
    }

    function test_the_focus_reaches_the_remove_button_and_the_actions_with_tab_and_enter_presses_them() {
        notify({ summary: "ben" });
        notify({ summary: "anna" }, [["reply", "antworten"], ["later", "später"]]);
        openOnMessages();
        const [row] = rows();
        verify(row.activeFocus);
        keyClick(Qt.Key_Tab);
        verify(findChild(row, "remove").activeFocus, "the remove button");
        keyClick(Qt.Key_Tab);
        verify(offers(row)[0].activeFocus, "antworten");
        keyClick(Qt.Key_Tab);
        verify(offers(row)[1].activeFocus, "später");
        keyClick(Qt.Key_Tab);
        verify(rows()[1].activeFocus, "then the next row");
        keyClick(Qt.Key_Backtab);
        keyClick(Qt.Key_Backtab);
        keyClick(Qt.Key_Backtab);
        verify(findChild(row, "remove").activeFocus);
        keyClick(Qt.Key_Return);
        compare(summaries(), ["ben"], "Enter on the remove button removes it");
        verify(rows()[0].activeFocus, "and the focus goes to the next row");
        compare(toaster.open.text, "meldung entfernt");
    }

    function test_delete_on_a_button_of_the_row_removes_the_row() {
        notify({ summary: "anna" }, [["reply", "antworten"]]);
        openOnMessages();
        offers(rows()[0])[0].forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Delete);
        compare(summaries(), []);
    }

    function offers(row): var {
        return Array.from(findChild(row, "offers").children).filter(child => child instanceof Button && child.visible);
    }

    function test_up_to_two_actions_stand_under_the_text_and_a_press_runs_the_action_and_not_the_default() {
        notify({ summary: "anna", body: "lunch at noon?" }, [["default", "open"], ["reply", "antworten"], ["later", "später"], ["mute", "stumm"]]);
        notify({ summary: "ben" });
        openOnMessages();
        const [ben, anna] = rows();
        verify(!findChild(ben, "offers").visible, "none without actions");
        const buttons = offers(anna);
        compare(buttons.map(button => button.text), ["antworten", "später"], "two, and not the default one");
        verify(buttons.every(button => button.variant === "quiet"));
        verify(buttons[0].mapToItem(anna, 0, 0).y >= findChild(anna, "body").y + findChild(anna, "body").height, "under the text");
        verify(anna.height >= findChild(anna, "body").y + findChild(anna, "body").height + buttons[0].height);
        mouseClick(buttons[1]);
        compare(calls, ["anna invoked later", "anna closed 2"]);
        verify(!side.open, "as a press on the row, the panel goes");
        compare(summaries(), ["ben"]);
    }

    function test_a_row_that_ran_out_offers_no_actions() {
        notify({ summary: "anna" }, [["reply", "antworten"]]);
        board.rows[0].notification.expire();
        openOnMessages();
        compare(summaries(), ["anna"]);
        verify(!findChild(rows()[0], "offers").visible);
    }

    function test_the_row_itself_still_runs_the_default_action_beside_its_buttons() {
        notify({ summary: "anna" }, [["default", "open"], ["reply", "antworten"]]);
        openOnMessages();
        mouseClick(rows()[0], 100, 12);
        compare(calls, ["anna invoked default", "anna closed 2"]);
    }

    function test_the_rows_start_right_under_the_facet_s_title_without_a_line_that_counts_them() {
        three();
        openOnMessages();
        compare(findChild(side, "count"), null);
        compare(rows()[0].mapToItem(named("rows").parent.parent, 0, 0).y, 0);
    }

    function test_a_press_on_a_row_runs_its_default_action_and_the_panel_goes() {
        three();
        openOnMessages();
        mouseClick(rows()[2]);
        compare(calls, ["anna invoked default", "anna closed 2"]);
        verify(!side.open);
        compare(summaries(), ["cleo", "ben"]);
    }

    function test_without_a_default_action_a_press_or_enter_brings_the_app_forward_and_the_panel_goes() {
        three();
        openOnMessages();
        keyClick(Qt.Key_Return);
        compare(Array.from(wanted.signalArguments[0]), ["org.example.chat", "chat"]);
        compare(calls, ["cleo closed 2"]);
        verify(!side.open);
    }

    function test_a_row_that_arrives_comes_in_on_top_and_keeps_the_focus_where_it_was() {
        three();
        openOnMessages();
        keyClick(Qt.Key_Down);
        const ben = rows()[1];
        notify({ summary: "dora" });
        compare(summaries(), ["dora", "cleo", "ben", "anna"]);
        verify(ben.activeFocus, "the rows that stay keep their focus");
    }

    function test_a_row_let_go_past_half_its_width_goes_on_to_its_full_width_fading_then_the_rest_close_the_gap() {
        const ticks = Glide.ticks(testCase);
        three();
        openOnMessages();
        Prefs.motion = "on";
        const ben = rows()[1];
        const anna = rows()[2];
        const annaWas = anna.y;
        pull(ben, 0.6, false);
        const pulled = ben.pulled;
        verify(pulled > 0.5 * ben.width);
        // Summed as the row sums it, so the last step equals it exactly.
        const fullWidth = pulled + (ben.width - pulled);
        const going = findChild(ben, "content");
        const goes = Glide.record(going, "x");
        const fades = Glide.record(going, "opacity");
        const closes = Glide.record(anna, "y");
        const since = Date.now();
        mouseRelease(ben, 10 + 0.6 * ben.width, ben.height / 2);
        tryVerify(() => summaries().length === 2, 1000);
        const leaving = Glide.strayOf([{ steps: goes, from: pulled, to: fullWidth }, { steps: fades, from: 1, to: 0 }], Tokens.durationQuick, easeOut, since, ticks);
        verify(leaving < 0.06, `on from where it was let go to its full width, fading as it goes, off by ${leaving}`);
        const apart = Glide.apartPerTick({ steps: goes, from: pulled, to: fullWidth }, { steps: fades, from: 1, to: 0 }, ticks);
        verify(apart.length > 0 && Math.max(...apart) < 0.01, `its way and its fade go as one, apart by ${apart}`);
        tryVerify(() => anna.y < annaWas, 1000, "then the rest close the gap");
        verify(closes[0].order > goes[goes.length - 1].order, "the rest wait for it");
    }

    function test_a_leaving_row_drifts_towards_the_trailing_edge_and_fades_then_the_rest_close_the_gap() {
        const ticks = Glide.ticks(testCase);
        three();
        openOnMessages();
        Prefs.motion = "on";
        const cleo = rows()[0];
        const ben = rows()[1];
        const benWas = ben.y;
        const going = findChild(cleo, "content");
        const drifts = Glide.record(going, "x");
        const fades = Glide.record(going, "opacity");
        const closes = Glide.record(ben, "y");
        const since = Date.now();
        keyClick(Qt.Key_Delete);
        tryVerify(() => summaries().length === 2, 1000);
        compare(summaries(), ["ben", "anna"]);
        tryVerify(() => closes.length > 0 && ben.y === 0, 1000, "the rest have closed the gap");
        const leaving = Glide.strayOf([{ steps: drifts, from: 0, to: Geometry.rowLeaveDrift }, { steps: fades, from: 1, to: 0 }], Tokens.durationQuick, easeOut, since, ticks);
        verify(leaving < 0.06, `it drifts and fades together, off by ${leaving}`);
        const left = drifts[drifts.length - 1].at;
        verify(closes[0].at >= left, "the rest wait for it");
        const closing = Glide.strayOf([{ steps: closes, from: benWas, to: 0 }], Tokens.durationModerate, easeBase, left, ticks);
        verify(closing < 0.06, `the rest close the gap, not jump: off by ${closing}`);
    }

    function test_the_others_make_room_along_ease_base_over_duration_moderate() {
        const ticks = Glide.ticks(testCase);
        Prefs.motion = "on";
        const column = createTemporaryObject(roomComponent, testCase);
        const row = column.second;
        const moved = Glide.record(row, "y");
        const faded = Glide.record(row, "opacity");
        const since = Date.now();
        column.gone = false;
        tryVerify(() => moved.length > 0 && !column.move.running, Tokens.durationModerate * 4, "it has made room");
        verify(faded.some(step => step.value > 0.2 && step.value < 1), "it fades up on its way, not only at its end");
        const stray = Glide.strayOf([{ steps: moved, from: 100, to: 0 }, { steps: faded, from: 0.2, to: 1 }], Tokens.durationModerate, easeBase, since, ticks);
        verify(stray < 0.06, `it follows ease-base over duration-moderate, moving and fading together, off by ${stray}`);
        compare(row.y, 0);
        compare(row.opacity, 1);
    }

    function test_a_row_that_comes_back_waits_unseen_until_the_rows_after_it_have_made_room_then_slides_in_from_above_and_fades_up() {
        const ticks = Glide.ticks(testCase);
        three();
        openOnMessages();
        keyClick(Qt.Key_Delete);
        waitForItemPolished(findChild(messages, "rows"));
        Prefs.motion = "on";
        const ben = rows()[0];
        compare(ben.y, 0, "the gap has closed");
        const glides = Glide.record(ben, "y");
        toaster.open.press();
        const cleo = rows()[0];
        compare(cleo.summary, "cleo");
        const fades = Glide.record(cleo, "opacity");
        const falls = Glide.record(cleo, "y");
        tryVerify(() => glides.length > 0, 1000, "ben makes room");
        compare(cleo.opacity, 0, "unseen while it waits");
        compare(cleo.y, -Geometry.rowEnterShift, "at its start, just above its place");
        tryVerify(() => ben.y === cleo.height && cleo.opacity === 1 && cleo.y === 0, Tokens.durationModerate * 4, "all at rest");
        const landed = glides[glides.length - 1];
        verify(fades.every(step => step.value === 0 || Glide.tickOf(step, ticks) >= Glide.tickOf(landed, ticks)), "never seen while ben glides");
        const stray = Glide.strayAfter(landed, [{ steps: fades, from: 0, to: 1 }, { steps: falls, from: -Geometry.rowEnterShift, to: 0 }], Tokens.durationModerate, landing, ticks);
        verify(stray < 0.06, `then it slides in from above and fades up together over duration-moderate, off by ${stray}`);
    }

    // A row named `name` comes at `at` of a bare column; its opacity and y are recorded, and the y of the row `below`.
    function arrive(column: var, at: int, name: string, below: string): var {
        const glides = Glide.record(findChild(column, below), "y");
        column.insert(at, name);
        const row = findChild(column, name);
        return {
            row: row,
            fades: Glide.record(row, "opacity"),
            falls: Glide.record(row, "y"),
            glides: glides
        };
    }

    // Whether a row arrive() recorded showed in no tick before the one the `glide` it waits for landed in.
    function unseenUntilLanded(arrival: var, glide: var, ticks: var): bool {
        const landedIn = Glide.tickOf(glide[glide.length - 1], ticks);
        return arrival.fades.every(step => step.value === 0 || Glide.tickOf(step, ticks) >= landedIn);
    }

    function test_a_row_that_comes_before_one_that_stays_waits_unseen_at_its_start_until_it_has_made_room_then_arrives() {
        const ticks = Glide.ticks(testCase);
        Prefs.motion = "on";
        const column = createTemporaryObject(arrivalComponent, testCase);
        const last = findChild(column, "last");
        const between = arrive(column, 1, "between", "last");
        tryVerify(() => between.glides.length > 0, 1000, "the row after it makes room");
        compare(between.row.opacity, 0, "unseen while it waits");
        compare(between.row.y, 30 - Geometry.rowEnterShift, "at its start, just above its place");
        tryVerify(() => last.y === 60 && between.row.opacity === 1 && between.row.y === 30, Tokens.durationModerate * 4, "all at rest");
        verify(unseenUntilLanded(between, between.glides, ticks), "never seen while the row after it glides");
        const stray = Glide.strayAfter(between.glides[between.glides.length - 1], [{ steps: between.fades, from: 0, to: 1 }, { steps: between.falls, from: 30 - Geometry.rowEnterShift, to: 30 }], Tokens.durationModerate, landing, ticks);
        verify(stray < 0.06, `then it comes from above with a fade along ease-landing over duration-moderate, off by ${stray}`);
    }

    function test_rows_that_come_together_before_one_that_stays_both_wait_unseen_until_it_has_made_room() {
        const ticks = Glide.ticks(testCase);
        Prefs.motion = "on";
        const column = createTemporaryObject(arrivalComponent, testCase);
        const lower = arrive(column, 0, "lower", "first");
        const upper = arrive(column, 0, "upper", "first");
        tryVerify(() => findChild(column, "first").y === 60 && upper.row.opacity === 1 && upper.row.y === 0 && lower.row.opacity === 1 && lower.row.y === 30, Tokens.durationModerate * 4, "all at rest");
        verify(lower.glides.length > 0, "the row after them made room");
        verify(unseenUntilLanded(upper, lower.glides, ticks), "the upper one is never seen while the row after both glides");
        verify(unseenUntilLanded(lower, lower.glides, ticks), "nor is the lower one");
    }

    function test_a_row_that_comes_at_the_end_arrives_at_once() {
        const ticks = Glide.ticks(testCase);
        Prefs.motion = "on";
        const column = createTemporaryObject(arrivalComponent, testCase);
        const since = Date.now();
        const end = arrive(column, 2, "end", "last");
        tryVerify(() => end.row.opacity === 1 && end.row.y === 60, Tokens.durationModerate * 4, "it has arrived");
        compare(end.glides, [], "nothing made room");
        const stray = Glide.strayOf([{ steps: end.fades, from: 0, to: 1 }, { steps: end.falls, from: 60 - Geometry.rowEnterShift, to: 60 }], Tokens.durationModerate, landing, since, ticks);
        verify(stray < 0.06, `it comes at once, from above with a fade, off by ${stray}`);
    }

    function test_rows_that_come_together_at_the_end_arrive_at_once() {
        const ticks = Glide.ticks(testCase);
        Prefs.motion = "on";
        const column = createTemporaryObject(arrivalComponent, testCase);
        const since = Date.now();
        const end = arrive(column, 2, "end", "last");
        const afterEnd = arrive(column, 3, "after end", "last");
        tryVerify(() => end.row.opacity === 1 && afterEnd.row.opacity === 1 && afterEnd.row.y === 90, Tokens.durationModerate * 4, "both have arrived");
        const stray = Glide.strayOf([{ steps: end.fades, from: 0, to: 1 }, { steps: afterEnd.fades, from: 0, to: 1 }], Tokens.durationModerate, landing, since, ticks);
        verify(stray < 0.06, `neither waits, as the row after the first comes too: off by ${stray}`);
    }

    function test_a_row_waiting_for_room_glides_on_unseen_as_a_newer_one_comes_before_it_and_both_arrive_once_the_rows_after_them_have_landed() {
        const ticks = Glide.ticks(testCase);
        Prefs.motion = "on";
        const column = createTemporaryObject(arrivalComponent, testCase);
        const last = findChild(column, "last");
        const between = arrive(column, 1, "between", "last");
        // Early in the glide, where the row after it still lies most in the waiting one's new place.
        tryVerify(() => between.glides.length > 0, 1000, "the row after it has set off");
        compare(between.row.opacity, 0, "still waiting");
        const top = arrive(column, 0, "top", "first");
        tryVerify(() => between.row.y === 60 && between.row.opacity === 1 && last.y === 90 && top.row.opacity === 1 && top.row.y === 0, Tokens.durationModerate * 4, "all at rest");
        verify(unseenUntilLanded(between, between.glides, ticks), "the one that waited is never seen while the row after it glides");
        verify(unseenUntilLanded(top, top.glides, ticks), "nor is the newer one while the rows after it glide");
        const stray = Glide.strayAfter(between.glides[between.glides.length - 1], [{ steps: between.fades, from: 0, to: 1 }, { steps: between.falls, from: 60 - Geometry.rowEnterShift, to: 60 }], Tokens.durationModerate, landing, ticks);
        verify(stray < 0.06, `then the one that waited comes from above with a fade along ease-landing over duration-moderate, off by ${stray}`);
    }

    function test_in_a_hidden_column_a_row_that_comes_before_another_stands_at_once() {
        Prefs.motion = "on";
        const column = createTemporaryObject(arrivalComponent, testCase, { visible: false });
        column.insert(1, "between");
        waitForItemPolished(column);
        compare(findChild(column, "between").opacity, 1);
        compare(findChild(column, "between").y, 30);
        compare(findChild(column, "last").y, 60);
    }

    function test_a_row_waiting_for_room_in_a_column_hidden_meanwhile_stands_at_once_as_a_newer_one_comes_before_it() {
        Prefs.motion = "on";
        const column = createTemporaryObject(arrivalComponent, testCase);
        column.insert(1, "between");
        waitForItemPolished(column);
        const between = findChild(column, "between");
        compare(between.opacity, 0, "waiting");
        column.visible = false;
        column.insert(0, "top");
        waitForItemPolished(column);
        compare(between.opacity, 1);
        compare(between.y, 60);
        compare(findChild(column, "top").opacity, 1);
        compare(findChild(column, "last").y, 90);
    }

    function test_under_reduced_motion_a_row_that_comes_before_another_stands_at_once() {
        const column = createTemporaryObject(arrivalComponent, testCase);
        column.insert(1, "between");
        waitForItemPolished(column);
        compare(findChild(column, "between").opacity, 1);
        compare(findChild(column, "between").y, 30);
        compare(findChild(column, "last").y, 60);
    }

    function test_under_reduced_motion_rows_go_at_once_and_the_undo_window_stays() {
        three();
        openOnMessages();
        pull(rows()[0], 0.6, true);
        compare(summaries(), ["ben", "anna"], "gone at once");
        waitForItemPolished(findChild(messages, "rows"));
        compare(rows()[0].y, 0, "the gap closed with the next layout");
        compare(toaster.open.total, toaster.undoWindow, "the window is the user's time, not motion");
        verify(toaster.undoWindow > 0);
    }

    // The words a pointer coming to rest on a text brings up, "" for none; coming on from another tip, they show at once.
    function tipOver(text: var): string {
        mouseMove(scene, 1, 1);
        Tips.hiddenAt = Date.now();
        mouseMove(text);
        return Tips.target === text ? Tips.text : "";
    }

    function test_a_cut_title_or_text_of_a_row_shows_whole_in_a_tip_the_text_with_all_its_lines() {
        notify({ summary: "anna", body: "lunch at noon?" });
        notify({ summary: testCase.longSummary, body: testCase.longBody });
        openOnMessages();
        const [cut, fits] = rows();
        compare(tipOver(findChild(cut, "body")), testCase.longBody, "the whole text");
        const tip = findChild(side, "tip");
        verify(tip.visible, "drawn in the panel");
        compare(findChild(tip, "words").lineCount, 4, "all its lines, the long one wrapped");
        compare(tipOver(findChild(cut, "summary")), testCase.longSummary, "the whole title");
        compare(tipOver(findChild(fits, "summary")), "");
        compare(tipOver(findChild(fits, "body")), "");
    }

    function test_keyboard_focus_on_a_row_with_a_cut_title_and_text_shows_no_tip() {
        notify({ summary: testCase.longSummary, body: testCase.longBody });
        openOnMessages();
        verify(rows()[0].activeFocus, "the newest row, from the keyboard");
        compare(Tips.target, null);
    }

    // Both themes: the tip of a long, cut text, drawn whole over its row.
    function test_contact_sheet_of_the_whole_text_of_a_cut_row_in_its_tip_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            init();
            notify({ summary: "Mia", body: "Can we move the call to Thursday afternoon?" });
            notify({ summary: testCase.longSummary, body: testCase.longBody });
            openOnMessages();
            compare(tipOver(findChild(rows()[0], "body")), testCase.longBody);
            tryVerify(() => rows().every(row => findChild(row, "icon").status !== Image.Loading));
            waitForRendering(scene);
            grabImage(scene).save(`messages-tip-sheet-${theme}.png`);
        }
    }

    // Both themes: the panel open on meldungen, with a picture, a long body and a row without body.
    function test_contact_sheet_of_the_notification_centre_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            init();
            notify({ appName: "updates", summary: "12 updates installed", image: "" });
            notify({ summary: "invoice 2026-10", body: "Your invoice for October is ready. It lists every build minute and every gigabyte of storage you used." });
            notify({ summary: "Mia", body: "Can we move the call to Thursday afternoon?" }, [["reply", "antworten"], ["later", "später"]]);
            openOnMessages();
            keyClick(Qt.Key_Down);
            tryVerify(() => rows().every(row => findChild(row, "icon").status !== Image.Loading));
            waitForRendering(scene);
            grabImage(scene).save(`messages-sheet-${theme}.png`);
        }
    }

    // Both themes: jobs running, paused, of unknown share, done and failed, above a notification.
    function test_contact_sheet_of_jobs_in_the_notification_centre_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            init();
            notify({ summary: "Mia", body: "Can we move the call to Thursday afternoon?" });
            job({ title: "Verschieben" }).end(111, "Auf dem Ziel ist kein Platz mehr.");
            job({ title: "Kopieren", totalFiles: 1, descriptionValue1: "file:///media/stick/urlaub.mkv", destUrl: "file:///media/stick" }).end(0, "");
            jobOf({ title: "Herunterladen", destUrl: "file:///data/Downloads" });
            job({ title: "Kopieren", processedFiles: 7, percent: 70 }).apply({ suspended: true });
            job();
            openOnMessages();
            waitForRendering(scene);
            grabImage(scene).save(`messages-jobs-sheet-${theme}.png`);
        }
    }

    function test_a_row_removed_as_it_still_arrives_leaves_in_the_share_of_duration_quick_it_shows() {
        three();
        openOnMessages();
        Prefs.motion = "on";
        const row = rows()[0];
        row.opacity = 0.8;
        row.leave();
        compare(findChild(row, "goingOut").duration, 0.8 * Tokens.durationQuick);
    }
}
