import QtQuick
import QtTest
import ClipboardCompositor
import RektaShell.Clipboard
import Settings

TestCase {
    id: testCase

    name: "ClipboardHistory"

    readonly property string text: "text/plain;charset=utf-8"
    readonly property var textTypes: ["text/plain", text]
    readonly property string marker: "application/x-rekta-shell-clipboard"

    // How many offers the watcher has finished with, read or dropped, since the test began.
    property int arrivals: 0
    property int ownOffers: 0
    property int clears: 0
    // Set by a test to have another program copy the moment the watcher says it is available.
    property bool copyOnceAvailable: false
    // Set by a test to have the program change right after the history has been told of an offer.
    property string appAfterOffer: ""

    ClipboardCompositor {
        id: compositor
    }

    ClipboardHistory {
        id: history
    }

    Connections {
        target: history.watcher

        function onCopied() {
            testCase.arrivals++;
        }
        function onDiscarded() {
            testCase.arrivals++;
        }
        function onOwnOffer() {
            testCase.ownOffers++;
        }
        function onCleared() {
            testCase.clears++;
        }
        function onAvailabilityChanged() {
            if (!testCase.copyOnceAvailable || !history.watcher.available)
                return;
            testCase.copyOnceAvailable = false;
            compositor.copy(testCase.textTypes, {
                [testCase.text]: "at once"
            });
        }
        function onOffered() {
            // After the history's own slot, whichever of the two runs first.
            if (testCase.appAfterOffer !== "")
                Qt.callLater(() => history.activeApplication = testCase.appAfterOffer);
        }
    }

    Layers {
        id: settings
    }

    component Shown: Item {
        required property string preview

        width: 100
        height: 1
    }

    ListView {
        id: view

        width: 100
        height: 1000
        model: history
        cacheBuffer: 100000

        delegate: Shown {}
    }

    Component {
        id: unconfigured

        ClipboardHistory {}
    }

    function decode(buffer) {
        return Array.from(new Uint8Array(buffer), code => String.fromCharCode(code)).join("");
    }

    function bytes(count, value) {
        const array = new Uint8Array(count);
        array.fill(value);
        return array.buffer;
    }

    function init() {
        arrivals = 0;
        ownOffers = 0;
        clears = 0;
        appAfterOffer = "";
        copyOnceAvailable = false;
        compositor.offersManager = true;
        compositor.silent = false;
        history.maxEntries = 50;
        history.maxPinned = 20;
        history.textLimit = 262144;
        history.imageLimit = 8388608;
        history.budget = 33554432;
        history.undoWindow = 5000;
        history.keepContent = true;
        history.activeApplication = "";
        verify(compositor.start());
        history.enabled = true;
        tryCompare(history.watcher, "available", true);
        tryCompare(compositor, "devices", 1);
    }

    function cleanup() {
        history.enabled = false;
        compositor.stop();
    }

    function field(row, role) {
        return history.data(history.index(row, 0), role);
    }

    function previews() {
        return Array.from({
                length: history.count
            }, (_, row) => field(row, ClipboardHistory.PreviewRole));
    }

    function idOf(row) {
        return field(row, ClipboardHistory.IdRole);
    }

    // A copy, waited for until the history has taken it in or turned it away.
    function copyWith(types, contents) {
        const before = arrivals;
        compositor.copy(types, contents);
        tryVerify(() => arrivals === before + 1, 5000, "the copy arrived");
    }

    function copyText(word) {
        copyWith(textTypes, {
                "text/plain": word,
                [text]: word
            });
    }

    // The view changes its items when the next frame polishes it.
    function followed() {
        tryVerify(() => shown().join() === previews().join(), 2000, "the view shows " + shown() + " for " + previews());
    }

    function shown() {
        return Array.from({
                length: view.count
            }, (_, row) => (view.itemAtIndex(row) as Shown)?.preview ?? "-");
    }

    function test_the_copied_text_is_the_first_entry_and_the_same_text_again_moves_up_and_never_stands_twice() {
        copyText("one");
        copyText("two");
        compare(previews(), ["two", "one"]);
        const firstId = idOf(1);
        const firstTime = field(1, ClipboardHistory.TimeRole).getTime();
        wait(5);
        copyText("one");
        compare(previews(), ["one", "two"]);
        compare(idOf(0), firstId);
        verify(field(0, ClipboardHistory.TimeRole).getTime() > firstTime, "the copy is dated anew");
        compare(history.count, 2);
    }

    function test_an_entry_has_its_kind_preview_lines_and_size() {
        copyText("\n\n  first line\nsecond\nthird");
        compare(field(0, ClipboardHistory.KindRole), "text");
        compare(field(0, ClipboardHistory.PreviewRole), "first line");
        compare(field(0, ClipboardHistory.LinesRole), 5);
        compare(field(0, ClipboardHistory.SizeRole), 27);
        compare(history.bytes, 27);
    }

    function test_a_text_ending_in_a_line_break_counts_no_empty_line_after_it() {
        copyText("first\nsecond\n");
        compare(field(0, ClipboardHistory.LinesRole), 2);
        copyText("first\nsecond");
        compare(field(0, ClipboardHistory.LinesRole), 2);
    }

    function test_the_kind_is_html_with_markup_files_with_a_list_and_image_for_a_picture() {
        copyWith(["text/html", text], {
                [text]: "bold",
                "text/html": "<b>bold</b>"
            });
        compare(field(0, ClipboardHistory.KindRole), "html");
        compare(field(0, ClipboardHistory.SizeRole), 4 + 11);
        copyWith(["text/uri-list", text], {
                [text]: "a.txt",
                "text/uri-list": "file:///tmp/a.txt\r\n"
            });
        compare(field(0, ClipboardHistory.KindRole), "files");
        copyWith(["image/png"], {
                "image/png": bytes(900, 7)
            });
        compare(field(0, ClipboardHistory.KindRole), "image");
        compare(field(0, ClipboardHistory.PreviewRole), "");
        compare(field(0, ClipboardHistory.LinesRole), 0);
        compare(field(0, ClipboardHistory.SizeRole), 900);
    }

    function test_a_long_line_is_cut_at_a_fixed_length_and_never_inside_a_character() {
        copyText("é".repeat(300));
        compare(field(0, ClipboardHistory.PreviewRole).length, 200);
        copyText("a".repeat(199) + "😀 tail");
        compare(field(0, ClipboardHistory.PreviewRole), "a".repeat(199));
    }

    function test_html_without_text_is_not_kept() {
        copyWith(["text/html"], {
                "text/html": "<b>only markup</b>"
            });
        compare(history.count, 0);
        compare(history.bytes, 0);
        copyText("after");
        compare(previews(), ["after"]);
    }

    function test_a_copy_marked_secret_never_appears_and_is_never_read() {
        compositor.copy(["text/plain", text, "x-kde-passwordManagerHint"], {
                [text]: "hunter2"
            });
        copyText("after");
        compare(compositor.receives, 1);
        compare(previews(), ["after"]);
    }

    function test_the_default_limits_are_the_ones_the_settings_say() {
        const fresh = unconfigured.createObject(testCase) as ClipboardHistory;
        compare(fresh.maxEntries, settings.builtIn.clipboardEntries);
        compare(fresh.maxPinned, settings.builtIn.clipboardPinned);
        compare(fresh.textLimit, settings.builtIn.clipboardText);
        compare(fresh.imageLimit, settings.builtIn.clipboardImage);
        compare(fresh.budget, settings.builtIn.clipboardBudget);
        compare(fresh.keepContent, settings.builtIn.clipboardKeep);
        compare(fresh.enabled, settings.builtIn.clipboardHistory);
        fresh.destroy();
    }

    function test_the_51st_entry_pushes_out_the_oldest_unpinned_one_and_the_pinned_stay() {
        copyText("e0");
        verify(history.pin(idOf(0)));
        for (let n = 1; n <= 50; ++n)
            copyText("e" + n);
        compare(history.count, 50);
        compare(field(0, ClipboardHistory.PreviewRole), "e0");
        compare(field(1, ClipboardHistory.PreviewRole), "e50");
        compare(field(49, ClipboardHistory.PreviewRole), "e2");
        copyText("e51");
        compare(history.count, 50);
        compare(field(0, ClipboardHistory.PreviewRole), "e0");
        compare(field(49, ClipboardHistory.PreviewRole), "e3");
    }

    function test_an_entry_over_the_size_limit_is_not_kept_and_the_others_stay() {
        history.textLimit = 100;
        copyText("kept");
        copyText("x".repeat(101));
        compare(previews(), ["kept"]);
        copyText("y".repeat(100));
        compare(history.count, 2);
        compare(field(0, ClipboardHistory.SizeRole), 100);
    }

    function test_the_budget_holds_and_the_oldest_unpinned_go_first() {
        history.budget = 1000;
        for (let n = 0; n < 12; ++n) {
            copyText(String(n).padStart(2, "0") + "x".repeat(98));
            verify(history.bytes <= 1000, "bytes " + history.bytes);
        }
        compare(history.count, 10);
        compare(history.bytes, 1000);
        compare(field(0, ClipboardHistory.PreviewRole).slice(0, 2), "11");
        compare(field(9, ClipboardHistory.PreviewRole).slice(0, 2), "02");
    }

    function test_pinned_entries_count_on_the_budget() {
        history.budget = 300;
        copyText("p".repeat(100));
        verify(history.pin(idOf(0)));
        for (let n = 0; n < 5; ++n)
            copyText(String(n) + "u".repeat(99));
        compare(history.count, 3);
        compare(history.bytes, 300);
        compare(field(0, ClipboardHistory.PinnedRole), true);
    }

    function test_a_copy_that_does_not_fit_beside_pinned_entries_is_not_kept_and_no_pinned_entry_goes() {
        history.budget = 300;
        for (const [pinned, word] of ["p", "q", "r"].entries()) {
            copyText(word.repeat(100));
            verify(history.pin(idOf(pinned)));
        }
        copyText("n".repeat(100));
        compare(history.count, 3);
        compare(field(0, ClipboardHistory.PinnedRole), true);
        compare(field(2, ClipboardHistory.PinnedRole), true);
        compare(field(2, ClipboardHistory.PreviewRole), "p".repeat(100));
    }

    function test_an_entry_exactly_as_large_as_the_budget_is_kept_alone() {
        history.budget = 1000;
        copyText("small");
        copyText("b".repeat(1000));
        compare(history.count, 1);
        compare(field(0, ClipboardHistory.SizeRole), 1000);
        compare(history.bytes, 1000);
    }

    function test_an_entry_larger_than_the_budget_is_not_kept_and_nothing_else_goes() {
        history.budget = 1000;
        copyText("small");
        copyText("b".repeat(1001));
        compare(previews(), ["small"]);
    }

    function test_a_removed_entry_comes_back_at_its_place_within_the_window() {
        copyText("a");
        copyText("b");
        copyText("c");
        history.remove(idOf(1));
        compare(previews(), ["c", "a"]);
        compare(history.bytes, 2);
        verify(history.undoable);
        verify(history.undo());
        compare(previews(), ["c", "b", "a"]);
        compare(history.bytes, 3);
        verify(!history.undoable);
    }

    function test_after_the_window_a_removed_entry_is_gone_and_undo_does_nothing() {
        history.undoWindow = 200;
        copyText("a");
        copyText("b");
        history.remove(idOf(0));
        tryCompare(history, "undoable", false);
        verify(!history.undo());
        compare(previews(), ["a"]);
    }

    function test_the_window_runs_on_the_clock_even_when_its_timer_is_late() {
        history.undoWindow = 150;
        copyText("a");
        history.remove(idOf(0));
        const until = Date.now() + 200;
        while (Date.now() < until) {
        }
        verify(!history.undo());
        compare(history.count, 0);
    }

    function test_two_removals_are_undone_one_by_one_the_latest_first() {
        copyText("a");
        copyText("b");
        copyText("c");
        history.remove(idOf(0));
        history.remove(idOf(0));
        compare(previews(), ["a"]);
        verify(history.undo());
        compare(previews(), ["b", "a"]);
        verify(history.undo());
        compare(previews(), ["c", "b", "a"]);
        verify(!history.undo());
    }

    function test_a_removal_can_be_undone_or_forgotten_by_its_own_number() {
        copyText("a");
        copyText("b");
        copyText("c");
        const first = history.remove(idOf(0));
        const second = history.remove(idOf(0));
        verify(history.undo(first));
        compare(previews(), ["c", "a"]);
        verify(!history.undo(first), "only once");
        verify(!history.undo(0), "0 is no removal, not the latest");
        history.forget(first);
        verify(history.undoable, "the other one still waits");
        history.forget(second);
        verify(!history.undoable);
        verify(!history.undo(second));
        compare(previews(), ["c", "a"]);
        compare(history.remove(12345), 0);
    }

    function test_a_copy_of_what_waits_in_the_bin_supersedes_it() {
        copyText("a");
        history.remove(idOf(0));
        copyText("a");
        compare(previews(), ["a"]);
        verify(!history.undoable);
        verify(!history.undo());
        compare(history.count, 1);
    }

    function test_clearing_removes_only_the_unpinned_and_undo_brings_all_of_them_back() {
        copyText("a");
        copyText("b");
        copyText("c");
        verify(history.pin(idOf(2)));
        history.clear();
        compare(previews(), ["a"]);
        verify(history.undo());
        compare(previews(), ["a", "c", "b"]);
        compare(field(0, ClipboardHistory.PinnedRole), true);
    }

    function test_clearing_nothing_leaves_nothing_to_undo() {
        history.clear();
        verify(!history.undoable);
        copyText("a");
        verify(history.pin(idOf(0)));
        history.clear();
        verify(!history.undoable);
    }

    function test_a_pinned_entry_does_not_expire_and_standing_first_an_unpinned_one_returns_to_its_time_place() {
        history.maxEntries = 3;
        copyText("old");
        verify(history.pin(idOf(0)));
        copyText("b");
        copyText("c");
        copyText("d");
        compare(previews(), ["old", "d", "c"]);
        history.unpin(idOf(0));
        compare(previews(), ["d", "c", "old"]);
        copyText("e");
        compare(previews(), ["e", "d", "c"]);
    }

    function test_pinning_stops_at_the_limit_and_a_pinned_entry_cannot_be_pinned_again() {
        history.maxPinned = 2;
        copyText("a");
        copyText("b");
        copyText("c");
        verify(history.pin(idOf(0)));
        verify(!history.pin(idOf(0)));
        verify(history.pin(idOf(1)));
        verify(!history.pin(idOf(2)));
        compare(field(2, ClipboardHistory.PinnedRole), false);
    }

    function test_an_entry_removed_while_pinned_comes_back_pinned_if_there_is_room() {
        copyText("a");
        verify(history.pin(idOf(0)));
        history.remove(idOf(0));
        verify(history.undo());
        compare(field(0, ClipboardHistory.PinnedRole), true);
    }

    function test_an_entry_removed_while_pinned_comes_back_unpinned_when_the_pins_are_full_by_then() {
        history.maxPinned = 1;
        copyText("a");
        verify(history.pin(idOf(0)));
        history.remove(idOf(0));
        copyText("b");
        verify(history.pin(idOf(0)));
        verify(history.undo());
        compare(previews(), ["b", "a"]);
        compare(field(1, ClipboardHistory.PinnedRole), false);
    }

    function test_copying_back_gives_others_exactly_the_stored_types_and_bytes_and_moves_the_entry_up() {
        copyText("older");
        const picture = bytes(5000, 200);
        copyWith(["text/html", "text/plain", text], {
                [text]: "words",
                "text/html": "<b>words</b>"
            });
        copyText("newest");
        const before = history.count;
        verify(history.copyBack(idOf(1)));
        tryCompare(testCase, "ownOffers", 1);
        compare(Array.from(compositor.clientTypes).sort(), [marker, "text/html", "text/plain", text].sort());
        compare(decode(compositor.paste(text)), "words");
        compare(decode(compositor.paste("text/plain")), "words");
        compare(decode(compositor.paste("text/html")), "<b>words</b>");
        compare(previews(), ["words", "newest", "older"]);
        compare(history.count, before);
        copyWith(["image/png"], {
                "image/png": picture
            });
        verify(history.copyBack(idOf(0)));
        tryCompare(testCase, "ownOffers", 2);
        compare(Array.from(compositor.clientTypes).sort(), [marker, "image/png"].sort());
        compare(Array.from(new Uint8Array(compositor.paste("image/png"))), Array.from(new Uint8Array(picture)));
        compare(history.count, before + 1);
    }

    function test_copying_back_is_no_new_copy_and_the_entry_keeps_its_program() {
        history.activeApplication = "org.example.editor";
        copyText("words");
        history.activeApplication = "org.example.other";
        copyText("later");
        const received = compositor.receives;
        verify(history.copyBack(idOf(1)));
        tryCompare(testCase, "ownOffers", 1);
        compare(compositor.receives, received);
        compare(field(0, ClipboardHistory.ApplicationRole), "org.example.editor");
        compare(history.count, 2);
    }

    function test_copying_back_does_nothing_for_an_unknown_entry_or_while_the_watcher_is_not_available() {
        copyText("a");
        copyText("b");
        verify(!history.copyBack(987654));
        ignoreWarning(new RegExp("clipboard history unavailable"));
        compositor.stop();
        tryCompare(history.watcher, "available", false);
        verify(!history.copyBack(idOf(1)));
        compare(previews(), ["b", "a"]);
    }

    function test_when_the_program_that_owns_the_copy_ends_the_newest_entry_is_offered_once_again() {
        copyText("kept");
        compositor.clear();
        tryCompare(testCase, "ownOffers", 1);
        compare(decode(compositor.paste(text)), "kept");
        compositor.clear();
        wait(100);
        compare(ownOffers, 1);
    }

    function test_the_entry_offered_again_is_the_newest_and_stays_one() {
        copyText("older");
        copyText("kept");
        compositor.clear();
        tryCompare(testCase, "ownOffers", 1);
        compare(decode(compositor.paste(text)), "kept");
        compare(previews(), ["kept", "older"]);
    }

    // The source ends; once the history has been told, an offer of its own would reach the compositor at once.
    function endSourceAndSeeNothingOffered() {
        compositor.clear();
        tryCompare(testCase, "clears", 1);
        wait(150);
        compare(ownOffers, 0);
        compare(compositor.clientTypes.length, 0);
    }

    function test_a_removed_entry_is_not_offered_again_and_no_other_entry_takes_its_place() {
        copyText("older");
        copyText("current");
        history.remove(idOf(0));
        endSourceAndSeeNothingOffered();
    }

    function test_after_clearing_no_pinned_entry_is_put_on_the_clipboard_when_the_source_ends() {
        copyText("pinned");
        verify(history.pin(idOf(0)));
        copyText("current");
        history.clear();
        endSourceAndSeeNothingOffered();
    }

    function test_a_removed_entry_that_came_back_is_offered_again_when_its_source_ends() {
        copyText("older");
        copyText("current");
        history.remove(idOf(0));
        verify(history.undo());
        compositor.clear();
        tryCompare(testCase, "ownOffers", 1);
        compare(decode(compositor.paste(text)), "current");
    }

    function test_a_copy_of_an_older_entry_is_the_one_offered_again_when_its_source_ends() {
        copyText("older");
        verify(history.pin(idOf(0)));
        copyText("newer");
        copyText("older");
        compositor.clear();
        tryCompare(testCase, "ownOffers", 1);
        compare(decode(compositor.paste(text)), "older");
    }

    function test_nothing_is_offered_again_when_the_copy_was_marked_secret() {
        copyText("earlier");
        compositor.copy(["text/plain", text, "x-kde-passwordManagerHint"], {
                [text]: "hunter2"
            });
        tryVerify(() => compositor.receives === 1, 5000);
        compositor.clear();
        wait(150);
        compare(ownOffers, 0);
        compare(compositor.clientTypes.length, 0);
    }

    function test_nothing_is_offered_again_unless_keeping_content_is_on() {
        history.keepContent = false;
        copyText("kept");
        compositor.clear();
        wait(150);
        compare(ownOffers, 0);
        compare(compositor.clientTypes.length, 0);
    }

    function test_nothing_is_offered_again_when_the_copy_was_not_kept() {
        copyText("earlier");
        history.textLimit = 10;
        copyText("x".repeat(11));
        compare(history.count, 1);
        compositor.clear();
        wait(150);
        compare(ownOffers, 0);
    }

    function test_a_history_that_is_off_reads_nothing_and_is_empty_and_starts_empty_when_it_is_on_again() {
        copyText("a");
        history.enabled = false;
        compare(history.count, 0);
        compare(history.bytes, 0);
        tryCompare(compositor, "devices", 0);
        compositor.copy(textTypes, {
                [text]: "while off"
            });
        wait(100);
        compare(compositor.receives, 1);
        compare(history.count, 0);
        history.enabled = true;
        tryCompare(compositor, "devices", 1);
        compare(history.count, 0);
        copyText("fresh");
        compare(previews(), ["fresh"]);
    }

    function test_turning_the_history_off_forgets_what_waits_in_the_bin() {
        copyText("a");
        history.remove(idOf(0));
        history.enabled = false;
        verify(!history.undoable);
        history.enabled = true;
        verify(!history.undo());
        compare(history.count, 0);
    }

    function test_the_program_is_the_one_that_had_the_keyboard_when_the_copy_was_offered() {
        history.activeApplication = "org.example.editor";
        appAfterOffer = "org.example.later";
        copyText("words");
        compare(field(0, ClipboardHistory.ApplicationRole), "org.example.editor");
        history.activeApplication = "org.example.now";
        copyText("quiet");
        compare(field(0, ClipboardHistory.ApplicationRole), "org.example.now");
    }

    function test_without_an_active_window_the_program_is_empty() {
        history.activeApplication = "";
        copyText("words");
        compare(field(0, ClipboardHistory.ApplicationRole), "");
    }

    function test_the_same_text_copied_again_takes_the_program_of_that_copy() {
        history.activeApplication = "org.example.editor";
        copyText("words");
        history.activeApplication = "org.example.other";
        copyText("words");
        compare(history.count, 1);
        compare(field(0, ClipboardHistory.ApplicationRole), "org.example.other");
    }

    function test_a_view_follows_every_change_of_the_list_in_place() {
        for (const word of ["a", "b", "c", "d", "e"])
            copyText(word);
        followed();
        verify(history.pin(idOf(3)));
        followed();
        verify(history.pin(idOf(4)));
        followed();
        copyText("a");
        followed();
        copyText("d");
        followed();
        history.unpin(idOf(0));
        followed();
        history.remove(idOf(2));
        followed();
        verify(history.undo());
        followed();
        history.clear();
        followed();
        verify(history.undo());
        followed();
        verify(history.copyBack(idOf(history.count - 1)));
        followed();
        compare(previews().length, 5);
    }

    function test_an_undo_into_a_full_list_lets_the_oldest_unpinned_go_so_the_limit_holds() {
        history.maxEntries = 3;
        copyText("a");
        copyText("b");
        copyText("c");
        history.remove(idOf(0));
        copyText("d");
        verify(history.undo());
        compare(previews(), ["d", "c", "b"]);
    }

    function test_lowering_a_limit_lets_the_oldest_unpinned_go_at_once() {
        copyText("a");
        copyText("b");
        copyText("c");
        history.maxEntries = 2;
        compare(previews(), ["c", "b"]);
        history.budget = 1;
        compare(previews(), ["c"]);
    }
    function test_a_copy_made_while_the_history_was_off_is_neither_read_nor_listed_when_it_is_switched_on() {
        history.enabled = false;
        tryCompare(compositor, "devices", 0);
        const received = compositor.receives;
        compositor.copy(textTypes, {
                [text]: "while off"
            });
        history.enabled = true;
        tryCompare(compositor, "devices", 1);
        copyText("fresh");
        compare(compositor.receives, received + 1);
        compare(previews(), ["fresh"]);
    }

    function test_the_program_of_an_earlier_copy_ending_after_the_switch_on_has_nothing_offered_again() {
        history.enabled = false;
        tryCompare(compositor, "devices", 0);
        compositor.copy(textTypes, {
            [text]: "while off"
        });
        history.enabled = true;
        tryCompare(history.watcher, "available", true);
        compare(clears, 0);
        endSourceAndSeeNothingOffered();
        compare(history.count, 0);
    }

    function test_switching_off_and_on_again_in_quick_succession_reads_and_lists_nothing_that_was_there() {
        compositor.copy(textTypes, {
            [text]: "standing"
        });
        tryCompare(history, "count", 1);
        const received = compositor.receives;
        for (let round = 0; round < 5; ++round) {
            history.enabled = false;
            history.enabled = true;
        }
        tryCompare(compositor, "devices", 1);
        tryCompare(history.watcher, "available", true);
        copyText("fresh");
        compare(compositor.receives, received + 1);
        compare(previews(), ["fresh"]);
    }

    function test_a_copy_made_as_soon_as_the_watcher_says_it_is_available_is_listed() {
        history.enabled = false;
        tryCompare(compositor, "devices", 0);
        copyOnceAvailable = true;
        history.enabled = true;
        tryCompare(history, "count", 1);
        compare(previews(), ["at once"]);
    }
}
