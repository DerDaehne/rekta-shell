pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import ClipboardCompositor
import RektaShell.Clipboard
import Clip
import Rekta

TestCase {
    id: testCase

    name: "ClipPalette"
    visible: true
    when: windowShown
    width: 1000
    height: 800

    readonly property string plain: "text/plain;charset=utf-8"
    property int arrivals: 0
    property var said: []

    ClipboardCompositor {
        id: compositor
    }

    ClipboardHistory {
        id: kept

        maxPinned: 3
        maxEntries: 60
    }

    Connections {
        target: kept.watcher

        function onCopied() {
            testCase.arrivals++;
        }
    }

    Component {
        id: sceneComponent

        Item {
            id: scene

            anchors.fill: parent

            ClipPalette {
                objectName: "palette"
                anchors.fill: parent
                history: kept
                onClosed: {
                    if (parting)
                        shellToasts.show(parting.text, parting.options);
                }
                programName: id => id === "" ? "" : `Program ${id}`
                locale: Qt.locale("de_DE")
                onAnnounced: words => testCase.said = [...testCase.said, words]
            }

            Toaster {
                id: shellToasts

                objectName: "shellToaster"
                undoWord: "rückgängig"
                width: scene.width
            }
        }
    }

    SignalSpy {
        id: closedSpy

        signalName: "closed"
    }

    SignalSpy {
        id: settingsSpy

        signalName: "settingsAsked"
    }

    property Item scene
    property ClipPalette clips

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        compositor.offersManager = true;
        Prefs.motion = "off";
        verify(compositor.start());
        kept.enabled = true;
        tryVerify(() => kept.watcher.available);
        kept.activeApplication = "notes";
        said = [];
        makeScene();
        closedSpy.target = clips;
        closedSpy.clear();
        settingsSpy.target = clips;
        settingsSpy.clear();
    }

    function makeScene() {
        scene = createTemporaryObject(sceneComponent, testCase);
        clips = findChild(scene, "palette");
    }

    function cleanup() {
        scene?.destroy();
        kept.enabled = false;
        compositor.stop();
        Prefs.motion = "system";
        Prefs.density = "auto";
    }

    function decode(buffer: var): string {
        // An empty reply has no bytes to look at.
        return buffer.byteLength > 0 ? Array.from(new Uint8Array(buffer), code => String.fromCharCode(code)).join("") : "";
    }

    function copy(text: string) {
        const before = arrivals;
        compositor.copy(["text/plain", plain], {
            [plain]: text
        });
        tryCompare(testCase, "arrivals", before + 1);
    }

    // The last one copied is the first in the list.
    function showWith(texts: var) {
        texts.forEach(text => copy(text));
        clips.show();
    }

    function part(name: string): Item {
        return findChild(clips, name);
    }

    function field(): TextInput {
        return part("input") as TextInput;
    }

    function type(text: string) {
        for (const letter of text)
            keyClick(letter);
    }

    function slots(): var {
        return (part("list") as ClipList).slots().filter(slot => slot.visible).sort((a, b) => a.y - b.y);
    }

    function rowOf(words: string): ClipRow {
        const slot = slots().find(slot => slot.entry?.preview === words);
        return slot ? findChild(slot, "row") as ClipRow : null;
    }

    // The labels and entries from top to bottom as they stand.
    function listed(): var {
        return slots().map(slot => slot.isLabel ? `[${(findChild(slot, "label") as MenuLabel).text}]` : slot.entry.preview);
    }

    function activeWords(): string {
        return clips.entryOf(clips.activeKey)?.preview ?? "";
    }

    function shellToast(): Toast {
        return (findChild(scene, "shellToaster") as Toaster).open;
    }

    function undoToast(): Toast {
        return (part("toasts") as Toaster).open;
    }

    function test_it_opens_with_the_field_focused_and_the_first_entry_active() {
        showWith(["alpha", "beta"]);
        verify(clips.open);
        verify(field().activeFocus);
        compare(listed(), ["[zuletzt]", "beta", "alpha"]);
        compare(activeWords(), "beta");
        verify(findChild(rowOf("beta"), "ring").visible);
        verify(!findChild(rowOf("alpha"), "ring").visible);
        verify(!part("fieldRing").visible, "the active row carries the ring instead of the field");
    }

    function test_it_stands_above_the_bar_centred_and_never_larger_than_rekta_s_palette_data() {
        return [
            { tag: "wide", w: 1000, h: 800, width: 640, height: 448 },
            { tag: "narrow", w: 400, h: 800, width: 368, height: 448 },
            { tag: "low", w: 1000, h: 500, width: 640, height: 350 },
            { tag: "lowest", w: 1000, h: 200, width: 640, height: 120 }
        ];
    }

    function test_it_stands_above_the_bar_centred_and_never_larger_than_rekta_s_palette(data: var) {
        scene.anchors.fill = undefined;
        scene.width = data.w;
        scene.height = data.h;
        showWith(Array.from({ length: 12 }, (_, k) => `entry ${k}`));
        const surface = part("surface");
        compare(surface.width, data.width);
        compare(surface.height, data.height);
        compare(surface.x, (data.w - data.width) / 2);
        compare(surface.y + surface.height, data.h - 56 - 8);
    }

    function test_typing_keeps_the_entries_whose_words_or_program_begin_with_every_typed_word() {
        kept.activeApplication = "mail";
        copy("green tea");
        kept.activeApplication = "notes";
        showWith(["green paint", "evergreen"]);
        type("green");
        compare(listed(), ["[zuletzt]", "green paint", "green tea"]);
        type(" mai");
        compare(listed(), ["[zuletzt]", "green tea"], "a word of the program counts too");
        compare(activeWords(), "green tea");
    }

    function test_arrows_wrap_and_home_and_end_go_to_the_ends_and_the_active_row_stays_in_view() {
        showWith(Array.from({ length: 30 }, (_, k) => `entry ${k}`));
        const list = part("list") as ClipList;
        keyClick(Qt.Key_Up);
        compare(activeWords(), "entry 0");
        tryVerify(() => rowInView(list, "entry 0"));
        keyClick(Qt.Key_Down);
        compare(activeWords(), "entry 29");
        tryCompare(list, "contentY", 0);
        keyClick(Qt.Key_End);
        compare(activeWords(), "entry 0");
        tryVerify(() => rowInView(list, "entry 0"));
        keyClick(Qt.Key_Home);
        compare(activeWords(), "entry 29");
        keyClick(Qt.Key_Down);
        compare(activeWords(), "entry 28");
    }

    function rowInView(list: ClipList, words: string): bool {
        const row = rowOf(words);
        if (!row)
            return false;
        const top = row.mapToItem(list, 0, 0).y;
        return top >= 0 && top + row.height <= list.height;
    }

    function test_enter_copies_the_active_entry_back_closes_and_says_copied_without_the_text() {
        showWith(["alpha", "beta"]);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        verify(!clips.open);
        compare(closedSpy.count, 1);
        tryVerify(() => decode(compositor.paste(plain)) === "alpha", 2000, "the selection holds the entry");
        verify(clips.endedCopied, "the bar's display says it");
        compare(shellToast(), null, "no toast does");
    }

    function test_closed_without_a_choice_nothing_counts_as_copied() {
        showWith(["alpha"]);
        clips.close();
        verify(!clips.endedCopied);
    }

    function test_escape_clears_the_text_first_and_then_closes() {
        showWith(["alpha", "beta"]);
        type("alp");
        compare(listed(), ["[zuletzt]", "alpha"]);
        keyClick(Qt.Key_Escape);
        verify(clips.open);
        compare(field().text, "");
        compare(listed(), ["[zuletzt]", "beta", "alpha"]);
        keyClick(Qt.Key_Escape);
        verify(!clips.open);
        compare(closedSpy.count, 1);
    }

    function test_tab_stays_in_the_field() {
        showWith(["alpha"]);
        keyClick(Qt.Key_Tab);
        verify(field().activeFocus);
        keyClick(Qt.Key_Backtab);
        verify(field().activeFocus);
    }

    function test_a_press_beside_it_closes_it_and_one_on_it_does_not() {
        showWith(["alpha"]);
        const surface = part("surface");
        mousePress(clips, surface.x + 5, surface.y + 5);
        mouseRelease(clips, surface.x + 5, surface.y + 5);
        verify(clips.open);
        mouseClick(clips, 5, 5);
        verify(!clips.open);
    }

    function test_a_click_on_a_row_copies_it_and_a_pointer_that_moves_over_one_makes_it_active() {
        showWith(["alpha", "beta"]);
        const row = rowOf("alpha");
        mouseMove(row, 40, 10);
        mouseMove(row, 44, 12);
        compare(activeWords(), "alpha");
        mouseClick(row, 44, 12);
        verify(!clips.open);
        tryVerify(() => decode(compositor.paste(plain)) === "alpha");
    }

    function test_a_row_that_comes_to_lie_under_a_still_pointer_is_not_made_active() {
        showWith(Array.from({ length: 12 }, (_, k) => `entry ${k}`));
        const at = rowOf("entry 11").mapToItem(clips, 44, 12);
        mouseMove(clips, at.x - 4, at.y);
        mouseMove(clips, at.x, at.y);
        keyClick(Qt.Key_Down);
        compare(activeWords(), "entry 10");
        copy("newest");
        tryVerify(() => rowOf("newest")?.contains(clips.mapToItem(rowOf("newest"), at.x, at.y)));
        mouseMove(clips, at.x, at.y);
        compare(activeWords(), "entry 10");
    }

    function test_a_row_names_its_program_time_and_lines_under_the_first_line_of_text() {
        copy("\n  first line\nsecond\nthird");
        const now = new Date();
        clips.clock = () => new Date(now.getTime() + 4 * 60000 + 5000);
        clips.show();
        const row = rowOf("first line");
        compare(findChild(row, "words").text, "first line");
        compare(findChild(row, "program").text, "Program notes");
        compare(findChild(row, "detail").text, " · vor 4 min · 4 zeilen");
        compare(row.Accessible.name, "text, first line, Program notes, vor 4 min, 4 zeilen");
    }

    function test_a_screen_reader_hears_the_active_entry_and_never_a_long_text_whole() {
        const long = "word ".repeat(39).trim();
        showWith([long]);
        tryVerify(() => said.length > 0);
        compare(said, [`text, ${long.slice(0, 60)}…, Program notes, gerade eben`]);
    }

    function test_each_way_opens_the_row_s_menu_and_escape_gives_the_field_the_keys_back_data() {
        return [
            { tag: "menu key", ask: () => keyClick(Qt.Key_Menu) },
            { tag: "shift f10", ask: () => keyClick(Qt.Key_F10, Qt.ShiftModifier) },
            { tag: "right click", ask: () => mouseClick(rowOf("alpha"), 60, 10, Qt.RightButton) },
            { tag: "right click over its buttons", ask: () => mouseClick(rowOf("alpha"), rowOf("alpha").width - 20, 20, Qt.RightButton) },
            { tag: "long press", ask: () => longPress(rowOf("alpha")) }
        ];
    }

    function longPress(row: Item) {
        const touch = touchEvent(row);
        touch.press(0, row, 60, 10).commit();
        wait(Tokens.durationLongPress + 100);
        touch.release(0, row, 60, 10).commit();
    }

    function test_each_way_opens_the_row_s_menu_and_escape_gives_the_field_the_keys_back(data: var) {
        showWith(["alpha", "beta"]);
        keyClick(Qt.Key_Down);
        data.ask();
        const menu = part("menu") as Menu;
        verify(menu.open);
        compare(activeWords(), "alpha");
        compare(menu.items().map(item => item.text), ["anheften", "entfernen", "verlauf leeren"]);
        keyClick(Qt.Key_Escape);
        verify(!menu.open);
        verify(clips.open);
        tryVerify(() => field().activeFocus);
        compare(activeWords(), "alpha");
    }

    function test_a_mouse_held_on_a_row_opens_no_menu() {
        showWith(["alpha"]);
        const row = rowOf("alpha");
        mousePress(row, 60, 10);
        wait(Tokens.durationLongPress + 100);
        verify(!(part("menu") as Menu).open);
        mouseRelease(row, 60, 10);
        verify(!clips.open, "a slow click is a click");
    }

    function test_tab_in_the_menu_closes_it_and_ends_in_the_field() {
        showWith(["alpha"]);
        keyClick(Qt.Key_Menu);
        keyClick(Qt.Key_Tab);
        verify(!(part("menu") as Menu).open);
        tryVerify(() => field().activeFocus);
    }

    function test_pinning_moves_the_entry_into_its_group_and_undo_moves_it_back_data() {
        return [
            { tag: "button", pin: () => mouseClick(findChild(rowOf("alpha"), "pin")) },
            { tag: "menu", pin: () => {
                    keyClick(Qt.Key_Down);
                    keyClick(Qt.Key_Down);
                    keyClick(Qt.Key_Menu);
                    keyClick(Qt.Key_Return);
                } }
        ];
    }

    function test_pinning_moves_the_entry_into_its_group_and_undo_moves_it_back(data: var) {
        showWith(["alpha", "beta", "gamma"]);
        data.pin();
        tryVerify(() => listed().join() === "[angeheftet],alpha,[zuletzt],gamma,beta");
        compare(undoToast().text, "eintrag angeheftet");
        tryVerify(() => field().activeFocus);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        tryVerify(() => listed().join() === "[zuletzt],gamma,beta,alpha");
        mouseClick(findChild(rowOf("alpha"), "pin"));
        tryVerify(() => listed()[0] === "[angeheftet]");
        mouseClick(findChild(rowOf("alpha"), "pin"));
        tryVerify(() => listed().join() === "[zuletzt],gamma,beta,alpha");
        compare(undoToast().text, "eintrag gelöst");
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        tryVerify(() => listed()[1] === "alpha" && listed()[0] === "[angeheftet]");
    }

    function test_a_group_without_a_match_loses_its_label() {
        showWith(["alpha", "beta"]);
        mouseClick(findChild(rowOf("alpha"), "pin"));
        tryVerify(() => listed().join() === "[angeheftet],alpha,[zuletzt],beta");
        type("b");
        compare(listed(), ["[zuletzt]", "beta"]);
        keyClick(Qt.Key_Backspace);
        type("a");
        compare(listed(), ["[angeheftet]", "alpha"]);
    }

    function test_no_more_than_the_limit_can_be_pinned_and_the_menu_says_so() {
        showWith(["one", "two", "three", "four"]);
        for (const words of ["one", "two", "three"]) {
            mouseClick(findChild(rowOf(words), "pin"));
            tryVerify(() => rowOf(words)?.pinned);
        }
        mouseClick(findChild(rowOf("four"), "pin"));
        wait(50);
        verify(!rowOf("four").pinned);
        const blocked = findChild(rowOf("four"), "pin");
        verify(blocked.disabled);
        compare(blocked.label, "anheften (höchstens 3)");
        keyClick(Qt.Key_End);
        keyClick(Qt.Key_Menu);
        compare((part("menu") as Menu).items()[0].label, "anheften (höchstens 3)");
    }

    function test_removing_hands_the_active_place_to_the_next_entry_then_the_one_before_then_the_field() {
        showWith(["alpha", "beta", "gamma"]);
        keyClick(Qt.Key_Down);
        compare(activeWords(), "beta");
        removeByMenu();
        tryVerify(() => activeWords() === "alpha");
        compare(undoToast().text, "eintrag entfernt");
        removeByMenu();
        tryVerify(() => activeWords() === "gamma");
        removeByMenu();
        tryCompare(clips, "activeKey", -1);
        tryVerify(() => field().activeFocus);
        verify(part("fieldRing").visible);
    }

    function removeByMenu() {
        keyClick(Qt.Key_Menu);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        tryVerify(() => field().activeFocus);
    }

    function test_ctrl_z_brings_a_removed_entry_back_to_its_place_while_the_toast_stands() {
        showWith(["alpha", "beta", "gamma"]);
        mouseClick(findChild(rowOf("beta"), "remove"));
        tryVerify(() => listed().join() === "[zuletzt],gamma,alpha");
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        tryVerify(() => listed().join() === "[zuletzt],gamma,beta,alpha");
        compare(undoToast(), null);
    }

    function test_an_undo_still_offered_goes_on_in_the_shell_s_toaster_once_the_palette_has_gone() {
        showWith(["alpha", "beta"]);
        mouseClick(findChild(rowOf("beta"), "remove"));
        tryCompare(kept, "count", 1);
        keyClick(Qt.Key_Escape);
        const toast = shellToast();
        compare(toast.text, "eintrag entfernt");
        clips.destroy();
        wait(0);
        toast.undo();
        compare(kept.count, 2);
    }

    // The pointer rests on the toast until well after its window would have run out.
    function holdPastTheWindow(toaster: Toaster, toast: Toast) {
        wait(300);
        mouseMove(scene, 5, 5);
        mouseMove(toast, toast.width / 2 - 4, toast.height / 2);
        mouseMove(toast, toast.width / 2, toast.height / 2);
        verify(toast.held);
        wait(toaster.undoWindow + 300);
        compare(toaster.open, toast, "the pointer holds it");
    }

    function test_an_undo_toast_held_by_the_pointer_still_brings_the_entry_back() {
        showWith(["alpha", "beta"]);
        mouseClick(findChild(rowOf("beta"), "remove"));
        tryCompare(kept, "count", 1);
        holdPastTheWindow(part("toasts") as Toaster, undoToast());
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        tryCompare(kept, "count", 2);
    }

    function test_an_undo_handed_on_and_held_by_the_pointer_still_brings_the_whole_history_back() {
        showWith(["alpha", "beta"]);
        mouseClick(part("clear"));
        tryCompare(kept, "count", 0);
        keyClick(Qt.Key_Escape);
        holdPastTheWindow(findChild(scene, "shellToaster") as Toaster, shellToast());
        shellToast().undo();
        compare(kept.count, 2);
    }

    function test_the_end_of_the_toast_frees_what_was_removed_data() {
        return [
            { tag: "it runs out or is sent away", end: () => (part("toasts") as Toaster).dismiss() },
            { tag: "another toast takes its place", end: () => mouseClick(findChild(rowOf("alpha"), "pin")) },
            { tag: "an entry is copied back", end: () => keyClick(Qt.Key_Return) },
            { tag: "it ends in the shell's toaster", end: () => {
                    keyClick(Qt.Key_Escape);
                    verify(kept.undoable);
                    (findChild(scene, "shellToaster") as Toaster).dismiss();
                } }
        ];
    }

    function test_the_end_of_the_toast_frees_what_was_removed(data: var) {
        showWith(["alpha", "beta"]);
        mouseClick(findChild(rowOf("beta"), "remove"));
        tryCompare(kept, "count", 1);
        tryVerify(() => activeWords() === "alpha");
        verify(kept.undoable);
        data.end();
        verify(!kept.undoable);
    }

    function test_removals_one_after_the_other_share_a_toast_that_brings_all_of_them_back() {
        showWith(["alpha", "beta", "gamma"]);
        mouseClick(findChild(rowOf("beta"), "remove"));
        tryVerify(() => rowOf("beta") === null);
        mouseClick(findChild(rowOf("alpha"), "remove"));
        tryVerify(() => rowOf("alpha") === null);
        compare(undoToast().text, "2 einträge entfernt");
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        tryVerify(() => listed().join() === "[zuletzt],gamma,beta,alpha");
        verify(!kept.undoable);
    }

    function test_an_undo_handed_on_outlives_a_new_removal_in_a_palette_opened_again() {
        showWith(["alpha", "beta", "gamma"]);
        mouseClick(findChild(rowOf("beta"), "remove"));
        tryCompare(kept, "count", 2);
        keyClick(Qt.Key_Escape);
        clips.show();
        mouseClick(findChild(rowOf("alpha"), "remove"));
        tryCompare(kept, "count", 1);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        tryVerify(() => listed().join() === "[zuletzt],gamma,alpha", 5000, "the palette's own offer comes first");
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        tryVerify(() => listed().join() === "[zuletzt],gamma,beta,alpha");
    }

    function test_removing_what_is_gone_leaves_an_earlier_removal_alone() {
        showWith(["alpha", "beta"]);
        mouseClick(findChild(rowOf("beta"), "remove"));
        tryCompare(kept, "count", 1);
        keyClick(Qt.Key_Escape);
        wait(50);
        clips.show();
        clips.remove(987654);
        compare(undoToast(), null, "nothing was removed, so nothing is said");
        compare(kept.count, 1);
        verify(kept.undoable);
    }

    function test_copying_back_reads_nothing_anew_as_it_closes() {
        showWith(["alpha", "beta"]);
        keyClick(Qt.Key_Down);
        const before = clips.entries;
        keyClick(Qt.Key_Return);
        verify(!clips.open);
        wait(50);
        verify(clips.entries === before);
    }

    function test_an_undo_handed_on_keeps_only_what_was_left_of_its_time() {
        showWith(["alpha", "beta"]);
        mouseClick(findChild(rowOf("beta"), "remove"));
        tryCompare(kept, "count", 1);
        wait(1000);
        keyClick(Qt.Key_Escape);
        verify(shellToast().total < 4500, `${shellToast().total} ms`);
    }

    function test_a_held_enter_that_opened_it_copies_nothing() {
        showWith(["alpha"]);
        clips.handleKey({
            key: Qt.Key_Return,
            modifiers: 0,
            isAutoRepeat: true
        });
        verify(clips.open);
    }

    function test_removing_the_last_entry_makes_the_one_right_before_it_active() {
        showWith(["alpha", "beta", "gamma"]);
        keyClick(Qt.Key_End);
        compare(activeWords(), "alpha");
        removeByMenu();
        tryVerify(() => activeWords() === "beta");
    }

    function test_a_right_click_beside_it_closes_it_too() {
        showWith(["alpha"]);
        mouseClick(clips, 5, 5, Qt.RightButton);
        verify(!clips.open);
    }

    function test_the_time_and_lines_stay_whole_when_the_program_s_name_is_long_data() {
        return [
            { tag: "wide", w: 1000 },
            { tag: "narrow", w: 360 }
        ];
    }

    function test_the_time_and_lines_stay_whole_when_the_program_s_name_is_long(data: var) {
        scene.anchors.fill = undefined;
        scene.width = data.w;
        scene.height = 800;
        clips.programName = () => "A program whose name is so long that it does not fit the row of the palette at all, not even nearly";
        showWith(["alpha\ntwo\nthree"]);
        const row = rowOf("alpha");
        const program = findChild(row, "program") as Text;
        const detail = findChild(row, "detail") as Text;
        verify(program.truncated);
        verify(program.width > 40, "enough of the name to tell it");
        verify(!detail.truncated, detail.text);
        compare(detail.text, " · gerade eben · 3 zeilen");
        verify(detail.width >= detail.implicitWidth);
        compare(detail.x, program.x + program.width);
        verify(detail.x + detail.width <= findChild(row, "pin").mapToItem(row, 0, 0).x);
    }

    function test_a_row_on_its_way_out_takes_no_press() {
        Prefs.motion = "on";
        showWith(["alpha", "beta"]);
        const row = rowOf("beta");
        verify(row.enabled);
        mouseClick(findChild(row, "remove"));
        tryVerify(() => !row.enabled);
        verify(row.visible, "it is still seen going");
    }

    function test_an_entry_without_a_program_begins_with_its_time() {
        kept.activeApplication = "";
        showWith(["alpha"]);
        compare(findChild(rowOf("alpha"), "detail").text, "gerade eben");
    }

    function test_the_field_s_hint_ends_in_an_ellipsis_where_it_does_not_fit() {
        scene.anchors.fill = undefined;
        scene.width = 300;
        scene.height = 800;
        showWith(["alpha"]);
        const hint = part("placeholder") as Text;
        verify(hint.truncated);
        compare(hint.elide, Text.ElideRight);
    }

    function test_the_times_move_on_at_the_minute() {
        const start = new Date(2026, 0, 1, 12, 0, 59, 900);
        let time = start;
        copy("alpha");
        clips.clock = () => time;
        clips.show();
        time = new Date(2026, 0, 1, 12, 1, 0, 0);
        tryCompare(clips, "now", time, 1000);
    }

    function test_an_empty_history_is_said_aloud() {
        clips.show();
        compare(said, ["Noch nichts kopiert."]);
    }

    function test_clearing_keeps_the_pinned_entries_and_undo_brings_all_others_back() {
        showWith(["alpha", "beta", "gamma"]);
        mouseClick(findChild(rowOf("alpha"), "pin"));
        tryVerify(() => rowOf("alpha")?.pinned);
        mouseClick(part("clear"));
        tryVerify(() => listed().join() === "[angeheftet],alpha");
        verify(!part("clear").visible, "nothing is left that it would clear");
        compare(undoToast().text, "verlauf geleert");
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        tryVerify(() => listed().join() === "[angeheftet],alpha,[zuletzt],gamma,beta");
    }

    function test_delete_and_backspace_edit_the_field_and_remove_no_entry() {
        showWith(["alpha", "beta"]);
        keyClick(Qt.Key_Delete);
        keyClick(Qt.Key_Backspace);
        type("al");
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Backspace);
        compare(field().text, "a");
        wait(20);
        compare(kept.count, 2);
    }

    function test_an_empty_history_says_so_and_that_passwords_are_never_kept() {
        clips.show();
        compare(findChild(part("empty"), "sentence").text, "Noch nichts kopiert.");
        compare((part("hint") as Hint).text, "Passwörter aus Passwortmanagern werden nie gespeichert.");
        verify(part("hint").visible);
        verify(!part("clear").visible);
        copy("alpha");
        tryVerify(() => listed().join() === "[zuletzt],alpha");
        compare(activeWords(), "alpha");
    }

    function test_a_filter_without_a_match_says_what_was_typed() {
        showWith(["alpha"]);
        type("xyz");
        compare(findChild(part("empty"), "sentence").text, "Nichts im Verlauf passt zu „xyz“.");
        verify(!part("hint").visible);
        verify(part("fieldRing").visible);
        keyClick(Qt.Key_Return);
        verify(clips.open, "there is nothing to copy");
    }

    function test_a_history_that_is_off_leads_to_the_settings() {
        kept.enabled = false;
        clips.show();
        compare(findChild(part("empty"), "sentence").text, "Der Verlauf ist aus.");
        const button = part("enable") as Button;
        verify(button.activeFocus);
        verify(!field().visible);
        keyClick(Qt.Key_Return);
        compare(settingsSpy.count, 1);
        verify(!clips.open);
    }

    function test_escape_closes_a_history_that_is_off() {
        kept.enabled = false;
        clips.show();
        keyClick(Qt.Key_Escape);
        verify(!clips.open);
    }

    function test_a_compositor_without_the_clipboard_protocol_is_told_as_a_failure() {
        kept.enabled = false;
        compositor.stop();
        compositor.offersManager = false;
        verify(compositor.start());
        kept.enabled = true;
        tryVerify(() => kept.watcher.unavailableReason !== "");
        clips.show();
        compare(findChild(part("empty"), "sentence").text, "Dieser Compositor erlaubt der Shell keinen Zugriff auf die Zwischenablage.");
        verify(findChild(part("empty"), "errorMark").visible);
        keyClick(Qt.Key_Escape);
        verify(!clips.open);
    }

    function test_a_copy_made_while_it_is_open_comes_in_on_top_and_the_active_entry_stays() {
        showWith(["alpha", "beta"]);
        copy("gamma");
        tryVerify(() => listed().join() === "[zuletzt],gamma,beta,alpha");
        compare(activeWords(), "beta");
    }

    function test_only_the_rows_near_the_view_are_built_as_it_opens() {
        scene.destroy();
        Array.from({ length: 50 }, (_, k) => `entry ${k}`).forEach(text => copy(text));
        makeScene();
        clips.show();
        const built = slots().filter(slot => findChild(slot, "row") !== null).length;
        verify(built >= 8, `the view is filled, ${built} built`);
        verify(built < 25, `${built} of 50 built`);
    }

    function test_the_row_s_buttons_are_as_large_as_the_density_s_controls_data() {
        return [
            { tag: "comfortable", side: 44 },
            { tag: "compact", side: 32 }
        ];
    }

    function test_the_row_s_buttons_are_as_large_as_the_density_s_controls(data: var) {
        Prefs.density = data.tag;
        showWith(["alpha"]);
        for (const name of ["pin", "remove"]) {
            const button = findChild(rowOf("alpha"), name);
            compare(button.width, data.side);
            compare(button.height, data.side);
        }
        compare(findChild(rowOf("alpha"), "pin").Accessible.name, "anheften");
        compare(findChild(rowOf("alpha"), "remove").Accessible.name, "entfernen");
    }

    function test_a_removed_row_drifts_away_before_the_rest_close_the_gap() {
        Prefs.motion = "on";
        showWith(["alpha", "beta", "gamma"]);
        const beta = rowOf("beta");
        const slot = slots().find(slot => slot.entry?.preview === "beta");
        mouseClick(findChild(beta, "remove"));
        tryVerify(() => slot.leaving > 0 && slot.leaving < 1);
        verify(slot.going);
        compare(activeWords() !== "beta", true);
        tryVerify(() => listed().join() === "[zuletzt],gamma,alpha");
    }

    function test_filtering_moves_no_row() {
        Prefs.motion = "on";
        showWith(["alpha", "beta", "avocado"]);
        type("a");
        waitForRendering(clips);
        const [, first, second] = slots();
        compare(first.opacity, 1);
        compare(second.y - first.y, first.height, "the rows stand at once");
    }
}
