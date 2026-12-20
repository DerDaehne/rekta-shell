import QtQuick
import QtTest
import ClipboardCompositor
import RektaShell.Clipboard

TestCase {
    id: testCase

    name: "Clipboard"

    readonly property string text: "text/plain;charset=utf-8"
    readonly property var textTypes: ["text/plain", text]

    // What the watcher said since the test began.
    property var offers: []
    property var copies: []
    property var drops: []
    property int owns: 0
    property int clears: 0
    // The longest the GUI thread went without running a 1 ms timer.
    property real longestGap: 0
    property real lastTick: 0

    ClipboardCompositor {
        id: compositor
    }

    ClipboardWatcher {
        id: watcher

        onOffered: (types, sensitive) => testCase.offers.push({
                types,
                sensitive
            })
        onCopied: (types, contents) => testCase.copies.push({
                types,
                contents
            })
        onDiscarded: reason => testCase.drops.push(reason)
        onOwnOffer: testCase.owns++
        onCleared: testCase.clears++
    }

    Timer {
        interval: 1
        repeat: true
        running: true
        onTriggered: {
            const now = Date.now();
            testCase.longestGap = Math.max(testCase.longestGap, now - testCase.lastTick);
            testCase.lastTick = now;
        }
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
        offers = [];
        copies = [];
        drops = [];
        owns = 0;
        clears = 0;
        longestGap = 0;
        lastTick = Date.now();
        compositor.offersManager = true;
        compositor.silent = false;
        watcher.textLimit = 262144;
        watcher.imageLimit = 8388608;
        watcher.readTimeout = 2000;
        verify(compositor.start());
        watcher.enabled = true;
        tryCompare(watcher, "available", true);
        tryCompare(compositor, "devices", 1);
    }

    function cleanup() {
        watcher.enabled = false;
        compositor.stop();
    }

    // A copy that is read to the end, after those before it: what a test waits for before it counts what was not read.
    function copyAndWait(word) {
        const before = copies.length;
        compositor.copy(textTypes, {
                "text/plain": word,
                [text]: word
            });
        tryVerify(() => copies.length === before + 1, 5000, "the copy of " + word + " arrived");
    }

    function test_a_copy_is_offered_once_with_its_types_and_arrives_unchanged() {
        compositor.copy(["text/plain", text, "TEXT"], {
                [text]: "hello clipboard"
            });
        tryVerify(() => copies.length === 1, 5000);
        compare(offers.length, 1);
        compare(offers[0].types, ["text/plain", text, "TEXT"]);
        compare(offers[0].sensitive, false);
        compare(Object.keys(copies[0].contents), [text]);
        compare(decode(copies[0].contents[text]), "hello clipboard");
        compare(compositor.receives, 1);
    }

    function test_an_offer_with_the_password_manager_hint_is_reported_and_never_received() {
        compositor.copy(["text/plain", text, "x-kde-passwordManagerHint"], {
                [text]: "secret"
            });
        tryVerify(() => offers.length === 1, 5000);
        compare(offers[0].sensitive, true);
        // The next copy is read after the secret one was passed over: had the secret one been received, that would count two.
        copyAndWait("after");
        compare(compositor.receives, 1);
        compare(offers.length, 2);
        compare(decode(copies[0].contents[text]), "after");
        compare(copies.length, 1);
    }

    function test_the_hint_counts_wherever_it_stands_among_the_types() {
        compositor.copy(["x-kde-passwordManagerHint", "text/plain", text], {
                [text]: "secret"
            });
        tryVerify(() => offers.length === 1, 5000);
        copyAndWait("after");
        compare(offers[0].sensitive, true);
        compare(compositor.receives, 1);
    }

    function test_the_primary_selection_is_neither_offered_nor_read() {
        compositor.copy(textTypes, {
                [text]: "highlighted"
            }, true);
        copyAndWait("copied");
        compare(offers.length, 1);
        compare(compositor.receives, 1);
    }

    function test_a_text_over_the_limit_is_dropped_whole() {
        watcher.textLimit = 100;
        compositor.copy(textTypes, {
                [text]: bytes(101, 97)
            });
        tryVerify(() => drops.length === 1, 5000);
        compare(drops[0], "too-large");
        copyAndWait("small");
        compare(copies.length, 1);
        compare(drops.length, 1);
    }

    function test_a_text_exactly_at_the_limit_is_kept() {
        watcher.textLimit = 100;
        compositor.copy(textTypes, {
                [text]: bytes(100, 97)
            });
        tryVerify(() => copies.length === 1, 5000);
        compare(new Uint8Array(copies[0].contents[text]).length, 100);
        compare(drops.length, 0);
    }

    function test_a_picture_has_its_own_limit() {
        watcher.textLimit = 100;
        watcher.imageLimit = 1000;
        compositor.copy(["image/png"], {
                "image/png": bytes(900, 7)
            });
        tryVerify(() => copies.length === 1, 5000);
        compare(new Uint8Array(copies[0].contents["image/png"]).length, 900);
        compositor.copy(["image/png"], {
                "image/png": bytes(1001, 7)
            });
        tryVerify(() => drops.length === 1, 5000);
        compare(drops[0], "too-large");
    }

    function test_one_type_over_its_limit_drops_the_whole_offer() {
        watcher.textLimit = 100;
        compositor.copy(["text/plain", text, "text/html"], {
                [text]: "short",
                "text/html": bytes(101, 60)
            });
        tryVerify(() => drops.length === 1, 5000);
        compare(copies.length, 0);
    }

    function test_only_the_types_the_history_keeps_are_read() {
        compositor.copy(["application/x-private", "image/webp", "image/png", text, "text/html", "text/uri-list"], {
                [text]: "words",
                "text/html": "<b>words</b>",
                "text/uri-list": "file:///tmp/a\r\n",
                "image/webp": bytes(10, 1),
                "image/png": bytes(10, 2)
            });
        tryVerify(() => copies.length === 1, 5000);
        compare(Object.keys(copies[0].contents).sort(), [text, "image/webp", "text/html", "text/uri-list"].sort());
        compare(compositor.receives, 4);
    }

    function test_an_offer_of_nothing_the_history_keeps_is_dropped() {
        compositor.copy(["application/x-private"], {});
        tryVerify(() => drops.length === 1, 5000);
        compare(drops[0], "unsupported");
        compare(compositor.receives, 0);
    }

    function test_a_source_that_never_answers_ends_at_the_time_limit_and_the_gui_thread_runs_on() {
        watcher.readTimeout = 2000;
        compositor.silent = true;
        longestGap = 0;
        compositor.copy(textTypes, {
                [text]: "never"
            });
        tryVerify(() => compositor.receives === 1, 5000);
        tryVerify(() => drops.length === 1, 5000);
        compare(drops[0], "timeout");
        // The timer ticks once more, so a gap that the delivery itself caused is counted.
        const delivered = Date.now();
        tryVerify(() => lastTick > delivered);
        // Reading on the GUI thread would have held the 1 ms timer up for the whole 2000 ms; a loaded machine alone stalls it for some 500 ms.
        verify(longestGap < 1000, "longest gap " + longestGap + " ms");
    }

    function test_a_second_copy_ends_the_reading_of_the_first() {
        watcher.readTimeout = 2000;
        compositor.silent = true;
        compositor.copy(textTypes, {
                [text]: "first"
            });
        tryVerify(() => compositor.receives === 1, 5000);
        compositor.silent = false;
        copyAndWait("second");
        compare(decode(copies[0].contents[text]), "second");
        // Past the first one's own time limit, which only a reading that went on could still reach.
        wait(2200);
        compare(copies.length, 1);
        compare(drops.length, 0);
    }

    function test_our_own_selection_is_given_to_others_byte_for_byte_and_never_counts_as_a_copy() {
        const picture = bytes(5000, 200);
        watcher.setSelection({
                "image/png": picture
            });
        tryCompare(testCase, "owns", 1);
        compare(Array.from(compositor.clientTypes).sort(), ["application/x-rekta-shell-clipboard", "image/png"]);
        compare(Array.from(new Uint8Array(compositor.paste("image/png"))), Array.from(new Uint8Array(picture)));
        watcher.setSelection({
                [text]: "words from the shell"
            });
        tryCompare(testCase, "owns", 2);
        compare(decode(compositor.paste(text)), "words from the shell");
        compare(copies.length, 0);
        compare(offers.length, 0);
        compare(compositor.receives, 0);
    }

    function test_replacing_our_own_selection_does_not_say_the_selection_ended() {
        watcher.setSelection({
                [text]: "one"
            });
        tryCompare(testCase, "owns", 1);
        watcher.setSelection({
                [text]: "two"
            });
        tryCompare(testCase, "owns", 2);
        compare(clears, 0);
    }

    function test_a_selection_taken_by_another_program_leaves_ours_unread_and_is_read_as_a_copy() {
        watcher.setSelection({
                [text]: "ours"
            });
        tryCompare(testCase, "owns", 1);
        copyAndWait("theirs");
        compare(owns, 1);
        compare(decode(copies[0].contents[text]), "theirs");
    }

    function test_clearing_our_selection_leaves_the_compositor_without_one() {
        watcher.setSelection({
                [text]: "ours"
            });
        tryCompare(testCase, "owns", 1);
        watcher.clearSelection();
        tryCompare(testCase, "clears", 1);
        compare(compositor.clientTypes.length, 0);
    }

    function test_a_selection_that_ends_is_reported_once() {
        copyAndWait("word");
        compositor.clear();
        tryCompare(testCase, "clears", 1);
        copyAndWait("again");
        compare(clears, 1);
    }

    function test_without_the_manager_the_watcher_says_why_it_cannot_see_copies() {
        watcher.enabled = false;
        compositor.stop();
        compositor.offersManager = false;
        verify(compositor.start());
        ignoreWarning(new RegExp("clipboard history unavailable: .*ext_data_control_manager_v1"));
        watcher.enabled = true;
        tryVerify(() => watcher.unavailableReason !== "", 5000);
        compare(watcher.available, false);
        verify(watcher.unavailableReason.indexOf("ext_data_control_manager_v1") >= 0, watcher.unavailableReason);
    }

    function test_without_a_compositor_the_watcher_says_there_is_no_display() {
        watcher.enabled = false;
        compositor.stop();
        watcher.enabled = true;
        tryVerify(() => watcher.unavailableReason !== "", 5000);
        compare(watcher.available, false);
        compare(watcher.unavailableReason, "No Wayland display is reachable.");
    }

    function test_a_disabled_watcher_holds_no_connection() {
        compare(compositor.devices, 1);
        watcher.enabled = false;
        tryCompare(compositor, "devices", 0);
        compare(watcher.available, false);
        compare(watcher.unavailableReason, "");
    }

    function test_what_a_stopped_watcher_had_queued_never_arrives() {
        compositor.copy(textTypes, {
                [text]: "late"
            });
        // The GUI thread stays busy while the watcher's thread posts what it saw; it is stopped before any of it is delivered.
        const busyUntil = Date.now() + 200;
        while (Date.now() < busyUntil) {
        }
        watcher.enabled = false;
        wait(100);
        compare(offers.length, 0);
        compare(copies.length, 0);
    }

    function test_a_copy_seen_while_the_watcher_stops_never_arrives() {
        for (let round = 0; round < 30; ++round) {
            compositor.copy(textTypes, {
                    [text]: "late"
                });
            watcher.enabled = false;
            wait(30);
            tryCompare(compositor, "devices", 0);
            watcher.enabled = true;
            tryCompare(compositor, "devices", 1);
        }
        wait(100);
        compare(offers.length, 0);
    }

    function test_a_program_that_stops_reading_our_selection_is_cut_off_at_the_time_limit() {
        watcher.readTimeout = 300;
        const size = 1048576;
        watcher.setSelection({
                "image/png": bytes(size, 9)
            });
        tryCompare(testCase, "owns", 1);
        const pasted = new Uint8Array(compositor.pasteAfter("image/png", 800)).length;
        verify(pasted < size, "the stalled reader still got " + pasted + " of " + size + " bytes");
    }
}
